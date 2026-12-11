// Schritt 3: ARM und FPGA sprechen über AXI miteinander.
//
//   ARM (Linux) --M_AXI_GP0--> axi3_lite_slave --> zybo_regs
//                                                    |
//          tick_gen (Core 1) --tick--> pattern_seq (Core 2) --> led_pwm (Core 3) --> LEDs
//
// Takt: FCLK0 aus dem PS, 100 MHz (von U-Boot SPL eingestellt).
`default_nettype none

module axi_demo (
    input  wire [3:0] sw,
    input  wire [3:0] btn,
    output wire [3:0] led
);
    // ---------------- Takt und Reset aus dem PS ----------------
    wire [3:0] fclk;
    wire [3:0] fclk_resetn;
    wire       clk;
    BUFG bufg_fclk0 (.I(fclk[0]), .O(clk));

    reg [2:0] rst_sync = 0;
    always @(posedge clk) rst_sync <= {rst_sync[1:0], fclk_resetn[0]};
    wire rst_n = rst_sync[2];

    // ---------------- AXI3 vom PS (M_AXI_GP0) ----------------
    wire [31:0] awaddr, araddr, wdata, rdata;
    wire [11:0] awid, arid, wid, bid, rid;
    wire [3:0]  wstrb;
    wire [1:0]  bresp, rresp;
    wire awvalid, awready, wvalid, wready, bvalid, bready;
    wire arvalid, arready, rvalid, rready, rlast, wlast;

    (* keep *) PS7 ps7_i (
        .FCLKCLK        (fclk),
        .FCLKRESETN     (fclk_resetn),

        .MAXIGP0ACLK    (clk),
        .MAXIGP0AWADDR  (awaddr),
        .MAXIGP0AWID    (awid),
        .MAXIGP0AWVALID (awvalid),
        .MAXIGP0AWREADY (awready),
        .MAXIGP0WDATA   (wdata),
        .MAXIGP0WID     (wid),
        .MAXIGP0WSTRB   (wstrb),
        .MAXIGP0WLAST   (wlast),
        .MAXIGP0WVALID  (wvalid),
        .MAXIGP0WREADY  (wready),
        .MAXIGP0BID     (bid),
        .MAXIGP0BRESP   (bresp),
        .MAXIGP0BVALID  (bvalid),
        .MAXIGP0BREADY  (bready),
        .MAXIGP0ARADDR  (araddr),
        .MAXIGP0ARID    (arid),
        .MAXIGP0ARVALID (arvalid),
        .MAXIGP0ARREADY (arready),
        .MAXIGP0RID     (rid),
        .MAXIGP0RDATA   (rdata),
        .MAXIGP0RRESP   (rresp),
        .MAXIGP0RLAST   (rlast),
        .MAXIGP0RVALID  (rvalid),
        .MAXIGP0RREADY  (rready)
    );

    wire [11:0] reg_waddr, reg_raddr;
    wire        reg_wr, reg_rd;
    wire [31:0] reg_wdata, reg_rdata;
    wire [3:0]  reg_wstrb;

    axi3_lite_slave #(.ADDR_BITS(12), .ID_BITS(12)) axi (
        .clk(clk), .rst_n(rst_n),
        .awaddr(awaddr), .awid(awid), .awvalid(awvalid), .awready(awready),
        .wdata(wdata), .wstrb(wstrb), .wvalid(wvalid), .wready(wready),
        .bid(bid), .bresp(bresp), .bvalid(bvalid), .bready(bready),
        .araddr(araddr), .arid(arid), .arvalid(arvalid), .arready(arready),
        .rid(rid), .rdata(rdata), .rresp(rresp), .rlast(rlast),
        .rvalid(rvalid), .rready(rready),
        .reg_waddr(reg_waddr), .reg_raddr(reg_raddr),
        .reg_wr(reg_wr), .reg_wdata(reg_wdata), .reg_wstrb(reg_wstrb),
        .reg_rd(reg_rd), .reg_rdata(reg_rdata)
    );

    // ---------------- Eingänge synchronisieren ----------------
    reg [7:0] in_s1 = 0, in_s2 = 0;
    always @(posedge clk) begin
        in_s1 <= {btn, sw};
        in_s2 <= in_s1;
    end

    // ---------------- Register und Cores ----------------
    wire [31:0] ctrl, led_value, brightness, div, tick_count;
    wire        tick;
    wire [3:0]  pattern;

    zybo_regs regs (
        .clk(clk), .rst_n(rst_n),
        .waddr(reg_waddr), .wr(reg_wr), .wdata(reg_wdata), .wstrb(reg_wstrb),
        .raddr(reg_raddr), .rdata(reg_rdata),
        .ctrl(ctrl), .led_value(led_value), .brightness(brightness), .div(div),
        .tick_count(tick_count), .inputs(in_s2)
    );

    tick_gen    core1 (.clk(clk), .rst_n(rst_n), .div(div),
                       .tick(tick), .tick_count(tick_count));

    pattern_seq core2 (.clk(clk), .rst_n(rst_n), .tick(tick),
                       .mode(ctrl[2:1]), .pattern(pattern));

    led_pwm     core3 (.clk(clk),
                       .enable(ctrl[0] ? pattern : led_value[3:0]),
                       .brightness(brightness), .led(led));
endmodule
