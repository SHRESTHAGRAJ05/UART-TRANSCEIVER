`timescale 1ns / 1ps

module uart_rx #(
    parameter int unsigned DATA_BITS   = 8,
    parameter int unsigned PARITY_MODE = 0, // 0: None, 1: Even, 2: Odd
    parameter int unsigned OVERSAMPLE  = 16
) (
    input  logic                 clk,
    input  logic                 rst_n,
    input  logic                 os_tick,
    input  logic                 rx_serial,
    input  logic                 rx_ready,
    output logic [DATA_BITS-1:0] rx_data,
    output logic                 rx_valid,
    output logic                 parity_err,
    output logic                 framing_err,
    output logic                 overrun_err
);

    typedef enum logic [2:0] {
        ST_IDLE   = 3'd0,
        ST_START  = 3'd1,
        ST_DATA   = 3'd2,
        ST_PARITY = 3'd3,
        ST_STOP   = 3'd4
    } rx_state_t;

    localparam int unsigned OS_W    = (OVERSAMPLE > 1) ? $clog2(OVERSAMPLE) : 1;
    localparam int unsigned BIT_W   = (DATA_BITS > 1) ? $clog2(DATA_BITS) : 1;
    localparam int unsigned MID_CNT = (OVERSAMPLE / 2) - 1; // 7 for 16x
    localparam int unsigned END_CNT = OVERSAMPLE - 1;       // 15 for 16x

    // 2-FF input synchronizer
    logic rx_sync_0, rx_sync;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rx_sync_0 <= 1'b1;
            rx_sync   <= 1'b1;
        end else begin
            rx_sync_0 <= rx_serial;
            rx_sync   <= rx_sync_0;
        end
    end

    rx_state_t            state_q, state_d;
    logic [OS_W-1:0]      os_cnt_q, os_cnt_d;
    logic [BIT_W-1:0]     bit_idx_q, bit_idx_d;
    logic [DATA_BITS-1:0] shift_q, shift_d;
    logic                 par_err_q, par_err_d;
    logic                 frm_err_q, frm_err_d;
    logic                 ovr_err_q, ovr_err_d;
    logic                 valid_q, valid_d;
    logic [DATA_BITS-1:0] data_q, data_d;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state_q   <= ST_IDLE;
            os_cnt_q  <= '0;
            bit_idx_q <= '0;
            shift_q   <= '0;
            par_err_q <= 1'b0;
            frm_err_q <= 1'b0;
            ovr_err_q <= 1'b0;
            valid_q   <= 1'b0;
            data_q    <= '0;
        end else begin
            state_q   <= state_d;
            os_cnt_q  <= os_cnt_d;
            bit_idx_q <= bit_idx_d;
            shift_q   <= shift_d;
            par_err_q <= par_err_d;
            frm_err_q <= frm_err_d;
            ovr_err_q <= ovr_err_d;
            valid_q   <= valid_d;
            data_q    <= data_d;
        end
    end

    logic expected_parity;
    assign expected_parity = (PARITY_MODE == 2) ? ~(^shift_q) : (^shift_q);

    always_comb begin
        state_d   = state_q;
        os_cnt_d  = os_cnt_q;
        bit_idx_d = bit_idx_q;
        shift_d   = shift_q;
        par_err_d = par_err_q;
        frm_err_d = frm_err_q;
        ovr_err_d = ovr_err_q;
        valid_d   = valid_q;
        data_d    = data_q;

        // Clear valid & error flags when downstream consumes the byte
        if (valid_q && rx_ready) begin
            valid_d   = 1'b0;
            par_err_d = 1'b0;
            frm_err_d = 1'b0;
            ovr_err_d = 1'b0;
        end

        case (state_q)
            ST_IDLE: begin
                os_cnt_d  = '0;
                bit_idx_d = '0;
                if (!rx_sync) begin
                    state_d = ST_START;
                end
            end

            ST_START: begin
                if (os_tick) begin
                    if (os_cnt_q == OS_W'(MID_CNT)) begin
                        if (!rx_sync) begin
                            os_cnt_d = '0;
                            state_d  = ST_DATA;
                        end else begin
                            state_d  = ST_IDLE; // False start / glitch
                        end
                    end else begin
                        os_cnt_d = os_cnt_q + 1'b1;
                    end
                end
            end

            ST_DATA: begin
                if (os_tick) begin
                    if (os_cnt_q == OS_W'(END_CNT)) begin
                        os_cnt_d = '0;
                        shift_d  = {rx_sync, shift_q[DATA_BITS-1:1]};
                        if (bit_idx_q == BIT_W'(DATA_BITS - 1)) begin
                            state_d = (PARITY_MODE != 0) ? ST_PARITY : ST_STOP;
                        end else begin
                            bit_idx_d = bit_idx_q + 1'b1;
                        end
                    end else begin
                        os_cnt_d = os_cnt_q + 1'b1;
                    end
                end
            end

            ST_PARITY: begin
                if (os_tick) begin
                    if (os_cnt_q == OS_W'(END_CNT)) begin
                        os_cnt_d  = '0;
                        par_err_d = (rx_sync != expected_parity);
                        state_d   = ST_STOP;
                    end else begin
                        os_cnt_d = os_cnt_q + 1'b1;
                    end
                end
            end

            ST_STOP: begin
                if (os_tick) begin
                    if (os_cnt_q == OS_W'(END_CNT)) begin
                        os_cnt_d  = '0;
                        frm_err_d = (rx_sync != 1'b1);
                        if (valid_q && !rx_ready) begin
                            ovr_err_d = 1'b1;
                        end
                        data_d  = shift_q;
                        valid_d = 1'b1;
                        state_d = ST_IDLE;
                    end else begin
                        os_cnt_d = os_cnt_q + 1'b1;
                    end
                end
            end

            default: begin
                state_d = ST_IDLE;
            end
        endcase
    end

    assign rx_data     = data_q;
    assign rx_valid    = valid_q;
    assign parity_err  = par_err_q;
    assign framing_err = frm_err_q;
    assign overrun_err = ovr_err_q;

endmodule