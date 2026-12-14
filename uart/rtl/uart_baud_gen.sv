`timescale 1ns / 1ps

module uart_baud_gen #(
    parameter int unsigned CLK_FREQ_HZ = 100_000_000,
    parameter int unsigned BAUD_RATE   = 115_200,
    parameter int unsigned OVERSAMPLE  = 16
) (
    input  logic clk,
    input  logic rst_n,
    output logic os_tick,    // 16x oversampling tick (1-cycle pulse)
    output logic baud_tick   // 1x TX baud tick (1-cycle pulse)
);

    localparam int unsigned OS_DIV   = CLK_FREQ_HZ / (BAUD_RATE * OVERSAMPLE);
    localparam int unsigned OS_W     = (OS_DIV > 1) ? $clog2(OS_DIV) : 1;
    localparam int unsigned BAUD_W   = (OVERSAMPLE > 1) ? $clog2(OVERSAMPLE) : 1;

    logic [OS_W-1:0]   os_cnt;
    logic [BAUD_W-1:0] baud_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            os_cnt    <= '0;
            baud_cnt  <= '0;
            os_tick   <= 1'b0;
            baud_tick <= 1'b0;
        end else begin
            os_tick   <= 1'b0;
            baud_tick <= 1'b0;

            if (os_cnt == OS_W'(OS_DIV - 1)) begin
                os_cnt  <= '0;
                os_tick <= 1'b1;

                if (baud_cnt == BAUD_W'(OVERSAMPLE - 1)) begin
                    baud_cnt  <= '0;
                    baud_tick <= 1'b1;
                end else begin
                    baud_cnt <= baud_cnt + 1'b1;
                end
            end else begin
                os_cnt <= os_cnt + 1'b1;
            end
        end
    end

endmodule