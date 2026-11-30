"""Tiny Tapeout RTL and gate-level test for the 43-byte UART frame."""

import cocotb
from cocotb.triggers import ClockCycles, FallingEdge


def iq_pins(symbol):
    # ui[0]=I and ui[1]=Q, while symbol bit1=I and bit0=Q.
    return ((symbol >> 1) & 1) | ((symbol & 1) << 1)


async def send_byte(dut, value):
    for shift in (6, 4, 2, 0):
        await FallingEdge(dut.clk)
        dut.ui_in.value = iq_pins((value >> shift) & 3)
        await ClockCycles(dut.clk, 2880)


async def send_frame(dut, frame):
    for value in frame:
        await send_byte(dut, value)


async def receive_byte(dut):
    await FallingEdge(dut.uart_tx)
    await ClockCycles(dut.clk, 62)
    assert int(dut.uart_tx.value) == 0, "missing UART start bit"
    value = 0
    for bit in range(8):
        await ClockCycles(dut.clk, 125)
        value |= int(dut.uart_tx.value) << bit
    await ClockCycles(dut.clk, 125)
    assert int(dut.uart_tx.value) == 1, "missing UART stop bit"
    return value


@cocotb.test()
async def uart_frame(dut):
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 8)
    await FallingEdge(dut.clk)
    dut.rst_n.value = 1

    frame = [0x55] * 9 + [0xAA, 0xA5] + list(range(32))
    sender = cocotb.start_soon(send_frame(dut, frame))
    for index, wanted in enumerate(frame):
        observed = await receive_byte(dut)
        assert observed == wanted, (
            f"UART byte {index}: got 0x{observed:02x}, expected 0x{wanted:02x}"
        )
    await sender
    assert (int(dut.uio_out.value) >> 7) & 1 == 0, "UART overrun"
