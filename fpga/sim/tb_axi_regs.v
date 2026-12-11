// Testbench: AXI3-Zugriffe wie vom Zynq-PS auf Slave + Registerblock + Cores.
// Ausführen: make -C fpga/sim
`timescale 1ns/1ps
`default_nettype none

module tb;
    reg clk = 0; always #5 clk = ~clk;
    reg rst_n = 0;

    reg  [31:0] awaddr = 0, araddr = 0, wdata = 0;
    reg  [11:0] awid = 0, arid = 0;
    reg  [3:0]  wstrb = 0;
    reg         awvalid = 0, wvalid = 0, bready = 0, arvalid = 0, rready = 0;
    wire        awready, wready, bvalid, arready, rvalid, rlast;
    wire [11:0] bid, rid;
    wire [1:0]  bresp, rresp;
    wire [31:0] rdata;

    wire [11:0] reg_waddr, reg_raddr;
    wire reg_wr, reg_rd;
    wire [31:0] reg_wdata, reg_rdata;
    wire [3:0] reg_wstrb;

    axi3_lite_slave dut (
        .clk(clk), .rst_n(rst_n),
        .awaddr(awaddr), .awid(awid), .awvalid(awvalid), .awready(awready),
        .wdata(wdata), .wstrb(wstrb), .wvalid(wvalid), .wready(wready),
        .bid(bid), .bresp(bresp), .bvalid(bvalid), .bready(bready),
        .araddr(araddr), .arid(arid), .arvalid(arvalid), .arready(arready),
        .rid(rid), .rdata(rdata), .rresp(rresp), .rlast(rlast),
        .rvalid(rvalid), .rready(rready),
        .reg_waddr(reg_waddr), .reg_raddr(reg_raddr), .reg_wr(reg_wr),
        .reg_wdata(reg_wdata), .reg_wstrb(reg_wstrb),
        .reg_rd(reg_rd), .reg_rdata(reg_rdata));

    wire [31:0] ctrl, led_value, brightness, div, tick_count;
    wire tick; wire [3:0] pattern, led;
    zybo_regs regs (.clk(clk), .rst_n(rst_n),
        .waddr(reg_waddr), .wr(reg_wr), .wdata(reg_wdata), .wstrb(reg_wstrb),
        .raddr(reg_raddr), .rdata(reg_rdata),
        .ctrl(ctrl), .led_value(led_value), .brightness(brightness), .div(div),
        .tick_count(tick_count), .inputs(8'hA5));
    tick_gen c1 (.clk(clk), .rst_n(rst_n), .div(div), .tick(tick), .tick_count(tick_count));
    pattern_seq c2 (.clk(clk), .rst_n(rst_n), .tick(tick), .mode(ctrl[2:1]), .pattern(pattern));
    led_pwm c3 (.clk(clk), .enable(ctrl[0] ? pattern : led_value[3:0]),
                .brightness(brightness), .led(led));

    integer errors = 0;

    // Schreibzugriff; AW und W mit einstellbarem Versatz wie beim echten PS
    task axi_write(input [31:0] a, input [31:0] d, input [11:0] id, input integer w_delay);
        begin
            @(posedge clk);
            awaddr <= a; awid <= id; awvalid <= 1;
            if (w_delay == 0) begin wdata <= d; wstrb <= 4'hF; wvalid <= 1; end
            bready <= 1;
            fork
                begin : aw
                    @(posedge clk); while (!awready) @(posedge clk);
                    awvalid <= 0;
                end
                begin : w
                    if (w_delay != 0) begin
                        repeat (w_delay) @(posedge clk);
                        wdata <= d; wstrb <= 4'hF; wvalid <= 1;
                    end
                    @(posedge clk); while (!wready) @(posedge clk);
                    wvalid <= 0;
                end
            join
            while (!bvalid) @(posedge clk);
            if (bid !== id) begin $display("FEHLER: BID %h statt %h", bid, id); errors = errors + 1; end
            @(posedge clk); bready <= 0;
        end
    endtask

    task axi_read(input [31:0] a, input [11:0] id, output [31:0] d);
        begin
            @(posedge clk);
            araddr <= a; arid <= id; arvalid <= 1; rready <= 1;
            @(posedge clk); while (!arready) @(posedge clk);
            arvalid <= 0;
            while (!rvalid) @(posedge clk);
            d = rdata;
            if (rid !== id || rlast !== 1'b1) begin
                $display("FEHLER: RID %h statt %h / RLAST %b", rid, id, rlast); errors = errors + 1;
            end
            @(posedge clk); rready <= 0;
        end
    endtask

    task check_reg(input [31:0] a, input [31:0] exp);
        reg [31:0] v;
        begin
            axi_read(a, 12'h123, v);
            if (v !== exp) begin
                $display("FEHLER: Lesen 0x%02h = %h, erwartet %h", a[7:0], v, exp); errors = errors + 1;
            end else
                $display("ok     Lesen 0x%02h = %h", a[7:0], v);
        end
    endtask

    reg [31:0] t1, t2;
    initial begin
        repeat (5) @(posedge clk); rst_n <= 1; repeat (3) @(posedge clk);

        check_reg(32'h4000_0000, 32'h5A59424F);
        check_reg(32'h4000_0010, 32'd25_000_000);
        check_reg(32'h4000_0018, 32'h0000_00A5);
        axi_write(32'h4000_001C, 32'hCAFEBABE, 12'h001, 0);
        check_reg(32'h4000_001C, 32'hCAFEBABE);
        axi_write(32'h4000_001C, 32'h12345678, 12'h7FF, 3);   // W kommt später
        check_reg(32'h4000_001C, 32'h12345678);

        // Core 1 schneller stellen und prüfen, dass er zählt
        axi_write(32'h4000_0010, 32'd10, 12'h002, 0);
        axi_read(32'h4000_0014, 12'h003, t1);
        repeat (200) @(posedge clk);
        axi_read(32'h4000_0014, 12'h004, t2);
        if (t2 - t1 < 18 || t2 - t1 > 22) begin
            $display("FEHLER: Ticks %0d -> %0d", t1, t2); errors = errors + 1;
        end else $display("ok     Core 1 zählt: %0d Ticks in 200 Takten", t2 - t1);

        // Handbetrieb: LED-Register direkt auf die LEDs
        axi_write(32'h4000_0004, 32'h0, 12'h005, 0);
        axi_write(32'h4000_0008, 32'h9, 12'h006, 0);
        repeat (300) @(posedge clk);
        if (led !== 4'h9) begin $display("FEHLER: LEDs %b statt 1001", led); errors = errors + 1; end
        else $display("ok     LEDs im Handbetrieb = %b", led);

        if (errors == 0) $display("ALLE TESTS BESTANDEN");
        else             $display("%0d FEHLER", errors);
        $finish;
    end
endmodule
