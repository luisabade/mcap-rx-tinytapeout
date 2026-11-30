# M-CAP digital receiver with UART — Tiny Tapeout SKY130 1×1

This project receives digital 4-QAM M-CAP I/Q comparator signals and decodes a 43-byte frame. It outputs the decoded ID and 32 payload bytes in parallel and transmits the reconstructed frame at 115200 baud, 8N1, on `uio[6]`.

The UART frame is nine `0x55` bytes, one `0xAA` SFD byte, one frame ID byte and 32 payload bytes. The detected phase rotation is available on `uio[4:3]` for debugging; it is never inserted into the UART stream.

The design targets a SKY130A 1×1 tile at 14.4 MHz. See [project documentation](docs/info.md) for the pinout and test procedure.

Local LibreLane hardening, Tiny Tapeout precheck and functional gate-level simulation passed. The local timing report still lists max slew violations in the slow corner, which require review before fabrication.
