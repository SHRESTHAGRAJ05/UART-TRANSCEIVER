`timescale 1ns / 1ps

module uart_tx #(
    parameter int unsigned DATA_BITS   = 8,
    parameter int unsigned PARITY_MODE = 0  // 0: None, 1: Even, 2: Odd
) (
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic                 baud_tick,
    input  logic [DATA_BITS-1:0] tx_data,
    input  logic                 tx_valid,
    output logic                 tx_ready,
    output logic                 tx_serial
);

    typedef enum logic [2:0] {
        ST_IDLE   = 3'd0,
        ST_START  = 3'd1,
        ST_DATA   = 3'd2,
        ST_PARITY = 3'd3,
        ST_STOP   = 3'd4
    } tx_state_t;

    localparam int unsigned BIT_W = (DATA_BITS > 1) ? $clog2(DATA_BITS) : 1;

    tx_state_t            state_q, state_d;
    logic [DATA_BITS-1:0] shift_q, shift_d;
    logic [BIT_W-1:0]     bit_idx_q, bit_idx_d;
    logic                 parity_q, parity_d;
    logic                 tx_serial_q, tx_serial_d;

    // Sequential state & data registers
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q     <= ST_IDLE;
            shift_q     <= '0;
            bit_idx_q   <= '0;
            parity_q    <= 1'b0;
            tx_serial_q <= 1'b1; // Idle line is high
        end else begin
            state_q     <= state_d;
            shift_q     <= shift_d;
            bit_idx_q   <= bit_idx_d;
            parity_q    <= parity_d;
            tx_serial_q <= tx_serial_d;
        end
    end

    // Combinational next-state & output logic (strict defaults -> zero latches)
    always_comb begin
        state_d     = state_q;
        shift_d     = shift_q;
        bit_idx_d   = bit_idx_q;
        parity_d    = parity_q;
        tx_serial_d = tx_serial_q;
        tx_ready    = 1'b0;

        case (state_q)
            ST_IDLE: begin
                tx_serial_d = 1'b1;
                tx_ready    = 1'b1;
                if (tx_valid) begin
                    shift_d   = tx_data;
                    bit_idx_d = '0;
                    parity_d  = (PARITY_MODE == 2) ? ~(^tx_data) : (^tx_data);
                    state_d   = ST_START;
                end
            end

            ST_START: begin
                if (baud_tick) begin
                    tx_serial_d = 1'b0; // Drive start bit
                    state_d     = ST_DATA;
                end
            end

            ST_DATA: begin
                if (baud_tick) begin
                    tx_serial_d = shift_q[0];
                    shift_d     = {1'b0, shift_q[DATA_BITS-1:1]};
                    if (bit_idx_q == BIT_W'(DATA_BITS - 1)) begin
                        state_d = (PARITY_MODE != 0) ? ST_PARITY : ST_STOP;
                    end else begin
                        bit_idx_d = bit_idx_q + 1'b1;
                    end
                end
            end

            ST_PARITY: begin
                if (baud_tick) begin
                    tx_serial_d = parity_q;
                    state_d     = ST_STOP;
                end
            end

            ST_STOP: begin
                if (baud_tick) begin
                    tx_serial_d = 1'b1; // Drive stop bit
                    state_d     = ST_IDLE;
                end
            end

            default: begin
                state_d     = ST_IDLE;
                tx_serial_d = 1'b1;
            end
        endcase
    end

    assign tx_serial = tx_serial_q;

endmodule