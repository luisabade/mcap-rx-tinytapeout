// Digital 4-QAM M-CAP receiver. Clock target: 14.4 MHz.
// I/Q are asynchronous comparator outputs. uo_out holds the latest byte;
// uio_out[0] toggles for each new byte and remains observable by an FPGA.
module tt_um_mcap_rx (
    input wire [7:0] ui_in,
    output reg [7:0] uo_out,
    input wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input wire ena,
    input wire clk,
    input wire rst_n
);
    wire unused = &{ena, uio_in, ui_in[7:4]};
    reg [1:0] iq_meta, iq_sync;
    reg [8:0] sample_div;
    reg [9:0] hist_i, hist_q;
    reg [3:0] sum_i, sum_q, fill, pointer;
    reg [1:0] previous_raw, rotation;
    reg [5:0] run_count, preamble_count;
    reg [1:0] state, sfd_count, symbol_count;
    reg [5:0] byte_count;
    reg [7:0] byte_shift;
    reg byte_toggle, frame_toggle, frame_done_toggle;
    localparam SCAN = 2'd0, LOCKED = 2'd1,
               SFD = 2'd2, DATA = 2'd3;

    wire sample_ce = sample_div == 9'd287;
    wire [3:0] next_i = sum_i + {3'b0, iq_sync[0]} - {3'b0, hist_i[9]};
    wire [3:0] next_q = sum_q + {3'b0, iq_sync[1]} - {3'b0, hist_q[9]};
    wire decided_i = next_i >= 4'd5;
    wire decided_q = next_q >= 4'd5;
    wire [1:0] raw = {decided_i ^ ui_in[2], decided_q ^ ui_in[3]};
    // Exact table from the MSP430 RX, bit1=I, bit0=Q.
    reg [1:0] corrected;
    always @* begin
        case (rotation)
            2'd0: corrected = raw;
            2'd1: corrected = {raw[0], ~raw[1]};
            2'd2: corrected = ~raw;
            default: corrected = {~raw[0], raw[1]};
        endcase
    end
    // For each raw symbol exactly one rotation maps it to 2'b01.
    function [1:0] preamble_rotation;
        input [1:0] symbol;
        begin
            case (symbol)
                2'b01: preamble_rotation = 2'd0;
                2'b00: preamble_rotation = 2'd1;
                2'b10: preamble_rotation = 2'd2;
                default: preamble_rotation = 2'd3;
            endcase
        end
    endfunction
    wire [5:0] next_run = raw == previous_raw ?
        (run_count == 6'd63 ? 6'd63 : run_count + 6'd1) : 6'd1;

    assign uio_oe = 8'b00111111;
    assign uio_out = {2'b00, frame_done_toggle, rotation,
                      (state == DATA), frame_toggle, byte_toggle};

    always @(posedge clk) begin
        if (!rst_n) begin
            iq_meta <= 0; iq_sync <= 0; sample_div <= 0;
            hist_i <= 0; hist_q <= 0; sum_i <= 0; sum_q <= 0;
            fill <= 0; pointer <= 4'd10;
            previous_raw <= 0; rotation <= 0; run_count <= 0;
            preamble_count <= 0; state <= SCAN; sfd_count <= 0;
            symbol_count <= 0; byte_count <= 0; byte_shift <= 0;
            uo_out <= 0; byte_toggle <= 0; frame_toggle <= 0;
            frame_done_toggle <= 0;
        end else begin
            iq_meta <= ui_in[1:0];
            iq_sync <= iq_meta;
            sample_div <= sample_ce ? 9'd0 : sample_div + 9'd1;
            if (sample_ce) begin
                hist_i <= {hist_i[8:0], iq_sync[0]};
                hist_q <= {hist_q[8:0], iq_sync[1]};
                sum_i <= next_i;
                sum_q <= next_q;
                if (fill < 4'd10) fill <= fill + 4'd1;
                if (pointer == 4'd10) begin
                    // Discard startup decisions until the majority window is full.
                    if (fill >= 4'd9) begin
                        case (state)
                            SCAN: begin
                                previous_raw <= raw;
                                run_count <= next_run;
                                if (next_run >= 6'd12) begin
                                    rotation <= preamble_rotation(raw);
                                    preamble_count <= next_run;
                                    state <= LOCKED;
                                end
                            end
                            LOCKED: begin
                                if (corrected == 2'b01) begin
                                    if (preamble_count < 6'd63)
                                        preamble_count <= preamble_count + 6'd1;
                                end else if (corrected == 2'b10 &&
                                             preamble_count >= 6'd20) begin
                                    sfd_count <= 2'd1;
                                    state <= SFD;
                                end else begin
                                    previous_raw <= raw;
                                    run_count <= 6'd1;
                                    state <= SCAN;
                                end
                            end
                            SFD: begin
                                if (corrected == 2'b10) begin
                                    if (sfd_count == 2'd3) begin
                                        state <= DATA;
                                        symbol_count <= 0;
                                        byte_count <= 0;
                                        byte_shift <= 0;
                                        frame_toggle <= ~frame_toggle;
                                    end else sfd_count <= sfd_count + 2'd1;
                                end else begin
                                    previous_raw <= raw;
                                    run_count <= 6'd1;
                                    state <= SCAN;
                                end
                            end
                            DATA: begin
                                byte_shift <= {byte_shift[5:0], corrected};
                                symbol_count <= symbol_count + 2'd1;
                                if (symbol_count == 2'd3) begin
                                    uo_out <= {byte_shift[5:0], corrected};
                                    byte_toggle <= ~byte_toggle;
                                    if (byte_count == 6'd32) begin
                                        state <= SCAN;
                                        run_count <= 0;
                                        preamble_count <= 0;
                                        frame_done_toggle <= ~frame_done_toggle;
                                    end else byte_count <= byte_count + 6'd1;
                                end
                            end
                        endcase
                    end
                    if (hist_i[8] != iq_sync[0]) begin
                        pointer <= iq_sync[0] == decided_i ? 4'd0 : 4'd2;
                    end else pointer <= 4'd1;
                end else pointer <= pointer + 4'd1;
            end
        end
    end
endmodule
