`timescale 1ns / 1ps

module uart_top #(
    parameter int unsigned CLK_FREQ_HZ = 100_000_000,
    parameter int unsigned BAUD_RATE   = 115_200,
    parameter int unsigned DATA_BITS   = 8,
    parameter int unsigned PARITY_MODE = 1, // Default 1 (Even) so parity logic is synthesized & tested
    parameter int unsigned OVERSAMPLE  = 16
) (
    input  logic                 clk,
    input  logic                 rst_n,
    // TX interface
    input  logic [DATA_BITS-1:0] tx_data,
    input  logic                 tx_valid,
    output logic                 tx_ready,
    output logic                 tx_serial,
    // RX interface
    input  logic                 rx_serial,
    input  logic                 rx_ready,
    output logic [DATA_BITS-1:0] rx_data,
    output logic                 rx_valid,
    output logic                 parity_err,
    output logic                 framing_err,
    output logic                 overrun_err
);

    logic os_tick;
    logic baud_tick;

    uart_baud_gen #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE),
        .OVERSAMPLE  (OVERSAMPLE)
    ) u_baud_gen (
        .clk       (clk),
        .rst_n     (rst_n),
        .os_tick   (os_tick),
        .baud_tick (baud_tick)
    );

    uart_tx #(
        .DATA_BITS   (DATA_BITS),
        .PARITY_MODE (PARITY_MODE)
    ) u_tx (
        .clk       (clk),
        .rst_n     (rst_n),
        .baud_tick (baud_tick),
        .tx_data   (tx_data),
        .tx_valid  (tx_valid),
        .tx_ready  (tx_ready),
        .tx_serial (tx_serial)
    );

    uart_rx #(
        .DATA_BITS   (DATA_BITS),
        .PARITY_MODE (PARITY_MODE),
        .OVERSAMPLE  (OVERSAMPLE)
    ) u_rx (
        .clk         (clk),
        .rst_n       (rst_n),
        .os_tick     (os_tick),
        .rx_serial   (rx_serial),
        .rx_ready    (rx_ready),
        .rx_data     (rx_data),
        .rx_valid    (rx_valid),
        .parity_err  (parity_err),
        .framing_err (framing_err),
        .overrun_err (overrun_err)
    );

endmodule