// Variant 2: the parallel RX plus a 115200-baud 8N1 UART transmitter.
// Reconstruct the nine 0x55 preamble bytes and 0xAA SFD so that the UART
// stream has the same 43-byte frame format as the MSP430 RX.
module tt_um_mcap_rx_uart (
    input wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input wire ena,
    input wire clk,
    input wire rst_n
);
    wire [7:0] rx_uio;
    wire [7:0] rx_oe;
    wire [7:0] rx_byte;
    tt_um_mcap_rx receiver (
        .ui_in(ui_in), .uo_out(rx_byte), .uio_in(uio_in),
        .uio_out(rx_uio), .uio_oe(rx_oe), .ena(ena),
        .clk(clk), .rst_n(rst_n)
    );

    reg seen_frame, seen_byte;
    reg header_active;
    reg [3:0] header_index;
    reg [7:0] pending_byte;
    reg pending_valid, overrun;
    reg [9:0] tx_shift;
    reg [6:0] baud_count;
    reg [3:0] bit_count;
    reg tx_busy;
    wire frame_event = rx_uio[1] != seen_frame;
    wire byte_event = rx_uio[0] != seen_byte;
    wire tx_pin = tx_busy ? tx_shift[0] : 1'b1;

    assign uo_out = rx_byte;
    assign uio_out = {overrun, tx_pin, rx_uio[5:0]};
    assign uio_oe = 8'b11111111;

    always @(posedge clk) begin
        if (!rst_n) begin
            seen_frame <= 0;
            seen_byte <= 0;
            header_active <= 0;
            header_index <= 0;
            pending_byte <= 0;
            pending_valid <= 0;
            overrun <= 0;
            tx_shift <= 10'h3ff;
            baud_count <= 0;
            bit_count <= 0;
            tx_busy <= 0;
        end else begin
            seen_frame <= rx_uio[1];
            seen_byte <= rx_uio[0];
            if (frame_event) begin
                header_active <= 1;
                header_index <= 0;
            end
            if (byte_event) begin
                if (pending_valid) overrun <= 1;
                pending_byte <= rx_byte;
                pending_valid <= 1;
            end

            if (tx_busy) begin
                if (baud_count == 7'd124) begin
                    baud_count <= 0;
                    tx_shift <= {1'b1, tx_shift[9:1]};
                    if (bit_count == 4'd9) begin
                        tx_busy <= 0;
                        bit_count <= 0;
                    end else bit_count <= bit_count + 4'd1;
                end else baud_count <= baud_count + 7'd1;
            end else if (header_active) begin
                tx_shift <= {1'b1,
                             (header_index == 4'd9 ? 8'haa : 8'h55),
                             1'b0};
                tx_busy <= 1;
                baud_count <= 0;
                bit_count <= 0;
                if (header_index == 4'd9) header_active <= 0;
                else header_index <= header_index + 4'd1;
            end else if (pending_valid && !byte_event) begin
                tx_shift <= {1'b1, pending_byte, 1'b0};
                tx_busy <= 1;
                baud_count <= 0;
                bit_count <= 0;
                pending_valid <= 0;
            end
        end
    end
endmodule
