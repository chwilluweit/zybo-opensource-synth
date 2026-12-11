// Schritt 4: Synthesizer im FPGA, gesteuert vom ARM.
//
//   ARM (Linux) --M_AXI_GP0--> axi3_lite_slave --+--> zybo_regs  (0x000..0x0FF, wie Schritt 3)
//                                                 +--> synth_regs (0x100..0x1FF)
//   synth_regs --> synth_core (4 Stimmen, Tiefpass) --> i2s_tx --> SSM2603 --> Kopfhörer/Line-Out
//   ARM I2C0 --EMIO--> ac_scl/ac_sda --> SSM2603 (Konfiguration aus Linux)
//
// Takt: FCLK0 aus dem PS, 100 MHz (von U-Boot SPL eingestellt).
`default_nettype none

module synth_top (
    input  wire [3:0] sw,
    input  wire [3:0] btn,
    output wire [3:0] led,

    // Audiocodec SSM2603
    output wire       ac_mclk,
    output wire       ac_bclk,
    output wire       ac_pblrc,
    output wire       ac_pbdat,
    output wire       ac_reclrc,
    output wire       ac_muten,
    inout  wire       ac_scl,
    inout  wire       ac_sda
);
    // ---------------- Takt und Reset aus dem PS ----------------
    wire [3:0] fclk;
    wire [3:0] fclk_resetn;
    wire       clk;
    BUFG bufg_fclk0 (.I(fclk[0]), .O(clk));

    wire scl_i, scl_o, scl_t, sda_i, sda_o, sda_t;   // I2C über EMIO
    wire [3:0] active;                                 // aktive Stimmen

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
        .MAXIGP0RREADY  (rready),

        // I2C0 des PS über EMIO auf die Codec-Pins
        .EMIOI2C0SCLI   (scl_i),
        .EMIOI2C0SCLO   (scl_o),
        .EMIOI2C0SCLTN  (scl_t),
        .EMIOI2C0SDAI   (sda_i),
        .EMIOI2C0SDAO   (sda_o),
        .EMIOI2C0SDATN  (sda_t)
    );

    // i2c_bb[0] = 1: Pins werden über AXI-Register gesteuert (Bit-Bang-Ersatz)
    //
    // Achtung: Die PS7-Ausgänge *TN sind "Treiber an, low-aktiv" und müssen
    // für IOBUF.T invertiert werden (so macht es auch der Vivado-Wrapper:
    // I2C0_SCL_T = ~I2C0_SCL_T_n). Ohne Invertierung zieht der Bus im
    // Leerlauf beide Leitungen auf 0 -- am Board nachgewiesen.
    wire [2:0] i2c_bb;
    IOBUF iobuf_scl (.I(i2c_bb[0] ? 1'b0 : scl_o), .T(i2c_bb[0] ? ~i2c_bb[1] : ~scl_t),
                     .O(scl_i), .IO(ac_scl));
    IOBUF iobuf_sda (.I(i2c_bb[0] ? 1'b0 : sda_o), .T(i2c_bb[0] ? ~i2c_bb[2] : ~sda_t),
                     .O(sda_i), .IO(ac_sda));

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
    wire [31:0] rdata_base, rdata_synth;
    assign reg_rdata = reg_raddr[8] ? rdata_synth : rdata_base;

    // CTRL-Standard: Bit 3 = LEDs zeigen aktive Stimmen
    zybo_regs #(.CTRL_RESET(32'h0000_0008)) regs (
        .clk(clk), .rst_n(rst_n),
        .waddr(reg_waddr), .wr(reg_wr && !reg_waddr[8]), .wdata(reg_wdata), .wstrb(reg_wstrb),
        .raddr(reg_raddr), .rdata(rdata_base),
        .ctrl(ctrl), .led_value(led_value), .brightness(brightness), .div(div),
        .tick_count(tick_count), .inputs(in_s2)
    );

    tick_gen    core1 (.clk(clk), .rst_n(rst_n), .div(div),
                       .tick(tick), .tick_count(tick_count));

    pattern_seq core2 (.clk(clk), .rst_n(rst_n), .tick(tick),
                       .mode(ctrl[2:1]), .pattern(pattern));

    led_pwm     core3 (.clk(clk),
                       .enable(ctrl[3] ? active : ctrl[0] ? pattern : led_value[3:0]),
                       .brightness(brightness), .led(led));

    // ---------------- Synthesizer ----------------
    wire [31:0]  sctrl;
    wire [7:0]   volume;
    wire [23:0]  attack, decay, release_;
    wire [15:0]  sustain, cutoff;
    wire [127:0] phase_inc;
    wire [3:0]   gate;
    wire         sample_req;
    wire signed [15:0] sample;

    reg [1:0] scl_s, sda_s;
    always @(posedge clk) begin
        scl_s <= {scl_s[0], scl_i};
        sda_s <= {sda_s[0], sda_i};
    end
    wire [5:0] i2c_status = {sda_t, scl_t, sda_o, scl_o, sda_s[1], scl_s[1]};

    reg [31:0] sample_count;
    always @(posedge clk)
        if (!rst_n) sample_count <= 0;
        else if (sample_req) sample_count <= sample_count + 1'b1;

    synth_regs sregs (
        .clk(clk), .rst_n(rst_n),
        .waddr(reg_waddr), .wr(reg_wr), .wdata(reg_wdata),
        .raddr(reg_raddr), .rdata(rdata_synth),
        .sctrl(sctrl), .volume(volume), .attack(attack), .decay(decay),
        .sustain(sustain), .release_(release_), .cutoff(cutoff),
        .phase_inc(phase_inc), .gate(gate),
        .i2c_bb(i2c_bb), .i2c_status(i2c_status),
        .active(active), .sample_count(sample_count)
    );

    synth_core synth (
        .clk(clk), .rst_n(rst_n), .sample_req(sample_req),
        .phase_inc(phase_inc), .gate(gate), .wave(sctrl[1:0]),
        .attack(attack), .decay(decay), .sustain(sustain), .release_(release_),
        .volume(volume), .cutoff(cutoff),
        .sample(sample), .active(active)
    );

    wire i2s_lrclk;
    i2s_tx i2s (
        .clk(clk), .rst_n(rst_n), .left(sample), .right(sample),
        .sample_req(sample_req),
        .mclk(ac_mclk), .bclk(ac_bclk), .lrclk(i2s_lrclk), .sdata(ac_pbdat)
    );
    assign ac_pblrc  = i2s_lrclk;
    assign ac_reclrc = i2s_lrclk;
    assign ac_muten  = sctrl[8];   // low = stumm
endmodule
