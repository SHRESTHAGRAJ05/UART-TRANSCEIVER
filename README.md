# Configurable UART Transceiver (`uart_top`) — SystemVerilog

A modular, parameterized UART (Universal Asynchronous Receiver-Transmitter) transmitter and receiver written in synthesizable SystemVerilog (`.sv`) for board-free RTL design, elaboration, synthesis, and self-checking simulation in AMD Vivado.

## Architecture & Modules

- **`rtl/uart_baud_gen.sv`**: Generates single-cycle `os_tick` (`OVERSAMPLE`x rate, default `16x`) and `baud_tick` (`1x` TX bit rate) enable pulses from `CLK_FREQ_HZ` and `BAUD_RATE` without creating gated or divided clocks.
- **`rtl/uart_tx.sv`**: Two-block FSM (`always_ff` + `always_comb`) with `ST_IDLE`, `ST_START`, `ST_DATA`, `ST_PARITY`, and `ST_STOP` states, `tx_valid`/`tx_ready` handshaking, LSB-first shifting, and configurable parity (`0`: None, `1`: Even, `2`: Odd).
- **`rtl/uart_rx.sv`**: Passes `rx_serial` through a 2-flip-flop synchronizer, detects start bits with `16x` oversampling, validates start-bit center (`os_cnt == 7`), samples data/parity/stop bits at mid-bit (`16` ticks), and tracks `parity_err`, `framing_err`, and `overrun_err`.
- **`rtl/uart_top.sv`**: Top-level wrapper wiring `uart_baud_gen`, `uart_tx`, and `uart_rx` with shared parameters (`CLK_FREQ_HZ`, `BAUD_RATE`, `DATA_BITS`, `PARITY_MODE`, `OVERSAMPLE`).

## Verification (`tb/tb_uart_top.sv`)

Self-checking SystemVerilog testbench covering:
1. **Loopback verification** across multiple byte patterns (`8'h55`, `8'hAA`, `8'h00`, `8'hFF`, `8'hA5`).
2. **Parity error injection** (`parity_err`).
3. **Framing error injection** via invalid stop bit (`framing_err`).
4. **Overrun error check** when a new byte arrives before `rx_ready` acknowledges the prior byte (`overrun_err`).

## Repository Structure

```text
.
├── rtl/
│   ├── uart_baud_gen.sv
│   ├── uart_tx.sv
│   ├── uart_rx.sv
│   └── uart_top.sv
├── tb/
│   └── tb_uart_top.sv
├── docs/
├── .gitignore
└── README.md
