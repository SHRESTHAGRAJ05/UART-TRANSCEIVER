
module tb_uart_top;

    localparam int unsigned CLK_FREQ_HZ = 100_000_000;
    localparam int unsigned BAUD_RATE   = 1_000_000; // Fast sim baud (1 bit = 1000 ns)
    localparam int unsigned DATA_BITS   = 8;
    localparam int unsigned PARITY_MODE = 1;         // Even parity
    localparam int unsigned OVERSAMPLE  = 16;
    localparam real         BIT_PERIOD  = 1_000_000_000.0 / BAUD_RATE;

    logic                 clk;
    logic                 rst_n;
    logic [DATA_BITS-1:0] tx_data;
    logic                 tx_valid;
    logic                 tx_ready;
    logic                 tx_serial;

    logic                 rx_serial;
    logic                 rx_serial_inj;
    logic                 use_loopback;
    logic                 rx_ready;
    logic [DATA_BITS-1:0] rx_data;
    logic                 rx_valid;
    logic                 parity_err;
    logic                 framing_err;
    logic                 overrun_err;

    int pass_count = 0;
    int fail_count = 0;

    // 100 MHz system clock
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Mux between clean TX->RX loopback and manual error injection
    assign rx_serial = use_loopback ? tx_serial : rx_serial_inj;

    uart_top #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE),
        .DATA_BITS   (DATA_BITS),
        .PARITY_MODE (PARITY_MODE),
        .OVERSAMPLE  (OVERSAMPLE)
    ) dut (
        .clk         (clk),
        .rst_n       (rst_n),
        .tx_data     (tx_data),
        .tx_valid    (tx_valid),
        .tx_ready    (tx_ready),
        .tx_serial   (tx_serial),
        .rx_serial   (rx_serial),
        .rx_ready    (rx_ready),
        .rx_data     (rx_data),
        .rx_valid    (rx_valid),
        .parity_err  (parity_err),
        .framing_err (framing_err),
        .overrun_err (overrun_err)
    );

    // Helper task: Send one byte over TX and verify RX loopback reception
    task automatic test_loopback_byte(input logic [7:0] data_byte);
        begin
            @(posedge clk);
            wait (tx_ready == 1'b1);
            tx_data  <= data_byte;
            tx_valid <= 1'b1;
            @(posedge clk);
            tx_valid <= 1'b0;

            // Wait for RX to assert valid
            wait (rx_valid == 1'b1);
            @(posedge clk);
            if (rx_data === data_byte && !parity_err && !framing_err && !overrun_err) begin
                $display("[PASS] Loopback byte 0x%02h received cleanly.", rx_data);
                pass_count++;
            end else begin
                $display("[FAIL] Loopback byte 0x%02h mismatch! Got 0x%02h (P:%b F:%b O:%b)",
                         data_byte, rx_data, parity_err, framing_err, overrun_err);
                fail_count++;
            end

            // Acknowledge RX byte
            rx_ready <= 1'b1;
            @(posedge clk);
            rx_ready <= 1'b0;
            @(posedge clk);
        end
    endtask

    // Helper task: Bit-bang a raw UART frame onto rx_serial_inj for fault injection
    task automatic inject_rx_frame(
        input logic [7:0] data_byte,
        input logic       parity_bit,
        input logic       stop_bit
    );
        begin
            rx_serial_inj <= 1'b0; // Start bit
            #(BIT_PERIOD);
            for (int i = 0; i < 8; i++) begin
                rx_serial_inj <= data_byte[i];
                #(BIT_PERIOD);
            end
            rx_serial_inj <= parity_bit;
            #(BIT_PERIOD);
            rx_serial_inj <= stop_bit;
            #(BIT_PERIOD);
            rx_serial_inj <= 1'b1;
        end
    endtask

    initial begin
        // Initialize signals
        rst_n         = 1'b0;
        tx_data       = 8'h00;
        tx_valid      = 1'b0;
        rx_ready      = 1'b0;
        use_loopback  = 1'b1;
        rx_serial_inj = 1'b1;

        repeat (10) @(posedge clk);
        rst_n = 1'b1;
        repeat (10) @(posedge clk);

        $display("--- TEST 1: Multi-Byte Loopback Verification ---");
        test_loopback_byte(8'h55); // Alternating 0101_0101
        test_loopback_byte(8'hAA); // Alternating 1010_1010
        test_loopback_byte(8'h00); // All zeros
        test_loopback_byte(8'hFF); // All ones
        test_loopback_byte(8'hA5); // Mixed pattern

        $display("--- TEST 2: Parity Mismatch Injection ---");
        use_loopback = 1'b0;
        // 0x55 has four 1s -> even parity is 0. Inject 1 to trigger parity_err.
        inject_rx_frame(8'h55, 1'b1, 1'b1);
        wait (rx_valid == 1'b1);
        @(posedge clk);
        if (parity_err === 1'b1 && framing_err === 1'b0) begin
            $display("[PASS] Parity error flag asserted as expected.");
            pass_count++;
        end else begin
            $display("[FAIL] Parity error flag did NOT assert!");
            fail_count++;
        end
        rx_ready <= 1'b1;
        @(posedge clk);
        rx_ready <= 1'b0;
        @(posedge clk);

        $display("--- TEST 3: Framing Error (Bad Stop Bit) Injection ---");
        // 0x3C has four 1s -> even parity is 0. Inject stop_bit = 0.
        inject_rx_frame(8'h3C, 1'b0, 1'b0);
        wait (rx_valid == 1'b1);
        @(posedge clk);
        if (framing_err === 1'b1 && parity_err === 1'b0) begin
            $display("[PASS] Framing error flag asserted as expected.");
            pass_count++;
        end else begin
            $display("[FAIL] Framing error flag did NOT assert!");
            fail_count++;
        end
        rx_ready <= 1'b1;
        @(posedge clk);
        rx_ready <= 1'b0;
        @(posedge clk);

        $display("--- TEST 4: Overrun Error Check ---");
        // Send first byte and deliberately hold rx_ready = 0
        inject_rx_frame(8'h12, 1'b0, 1'b1);
        wait (rx_valid == 1'b1);
        #(BIT_PERIOD * 2);
        // Send second byte while rx_valid is still unacknowledged
        inject_rx_frame(8'h34, 1'b1, 1'b1);
        @(posedge clk);
        if (overrun_err === 1'b1 && rx_data === 8'h34) begin
            $display("[PASS] Overrun error flag asserted when unread byte was overwritten.");
            pass_count++;
        end else begin
            $display("[FAIL] Overrun error check failed! (OVR:%b, Data:0x%02h)", overrun_err, rx_data);
            fail_count++;
        end
        rx_ready <= 1'b1;
        @(posedge clk);
        rx_ready <= 1'b0;

        repeat (20) @(posedge clk);
        $display("========================================");
        $display("SIMULATION SUMMARY: %0d PASSED, %0d FAILED", pass_count, fail_count);
        $display("========================================");
        if (fail_count == 0)
            $display("ALL TESTS PASSED!");
        else
            $display("SOME TESTS FAILED - CHECK WAVEFORMS.");
        $finish;
    end

endmodule