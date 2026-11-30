`default_nettype none
`timescale 1ns / 1ps

module tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n;
    reg ena;
    reg [7:0] ui_in;
    reg [7:0] uio_in;
    wire [7:0] uo_out;
    wire [7:0] uio_out;
    wire [7:0] uio_oe;
    wire uart_tx = uio_out[6];
`ifdef GL_TEST
    supply1 VPWR;
    supply0 VGND;
`endif

    tt_um_mcap_rx_uart user_project (
        .ui_in(ui_in), .uo_out(uo_out), .uio_in(uio_in),
        .uio_out(uio_out), .uio_oe(uio_oe),
`ifdef GL_TEST
        .VPWR(VPWR), .VGND(VGND),
`endif
        .ena(ena), .clk(clk), .rst_n(rst_n)
    );
endmodule

`default_nettype wire
