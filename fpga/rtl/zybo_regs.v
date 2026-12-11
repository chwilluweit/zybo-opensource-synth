// Registerblock, über AXI vom ARM aus erreichbar (Basis 0x4000_0000).
//
//  Offset Name     Zugriff Bedeutung
//  0x00   ID       R       0x5A59424F ("ZYBO")
//  0x04   CTRL     RW      [0] 1 = LEDs vom Mustergenerator, 0 = aus LED-Register
//                          [2:1] Muster (0 Zähler, 1 Lauflicht, 2 Pingpong, 3 Blinken)
//                          [3]   nur im Synth-Design: LEDs zeigen aktive Stimmen
//  0x08   LED      RW      [3:0] LED-Wert im Handbetrieb
//  0x0C   BRIGHT   RW      Helligkeit, 4 x 8 Bit (LED0 in [7:0])
//  0x10   DIV      RW      Tick-Periode in Takten bei 100 MHz
//  0x14   TICKS    R       Anzahl Ticks seit Reset
//  0x18   INPUT    R       [3:0] Schalter, [7:4] Taster
//  0x1C   SCRATCH  RW      frei, zum Testen
`default_nettype none

module zybo_regs #(
    parameter [31:0] CTRL_RESET = 32'h0000_0003
) (
    input  wire        clk,
    input  wire        rst_n,

    input  wire [11:0] waddr,
    input  wire        wr,
    input  wire [31:0] wdata,
    input  wire [3:0]  wstrb,
    input  wire [11:0] raddr,
    output reg  [31:0] rdata,

    output reg  [31:0] ctrl,
    output reg  [31:0] led_value,
    output reg  [31:0] brightness,
    output reg  [31:0] div,
    input  wire [31:0] tick_count,
    input  wire [7:0]  inputs
);
    reg [31:0] scratch;

    function [31:0] merge(input [31:0] old, input [31:0] new_, input [3:0] strb);
        integer b;
        begin
            for (b = 0; b < 4; b = b + 1)
                merge[b*8 +: 8] = strb[b] ? new_[b*8 +: 8] : old[b*8 +: 8];
        end
    endfunction

    always @(posedge clk) begin
        if (!rst_n) begin
            ctrl       <= CTRL_RESET;       // Standard: Mustergenerator an, Lauflicht
            led_value  <= 32'h0;
            brightness <= 32'hFFFF_FFFF;
            div        <= 32'd25_000_000;   // 4 Ticks pro Sekunde
            scratch    <= 32'h0;
        end else if (wr) begin
            case (waddr[7:2])
                6'h01: ctrl       <= merge(ctrl,       wdata, wstrb);
                6'h02: led_value  <= merge(led_value,  wdata, wstrb);
                6'h03: brightness <= merge(brightness, wdata, wstrb);
                6'h04: div        <= merge(div,        wdata, wstrb);
                6'h07: scratch    <= merge(scratch,    wdata, wstrb);
                default: ;
            endcase
        end
    end

    always @(posedge clk) begin
        case (raddr[7:2])
            6'h00: rdata <= 32'h5A59_424F;
            6'h01: rdata <= ctrl;
            6'h02: rdata <= led_value;
            6'h03: rdata <= brightness;
            6'h04: rdata <= div;
            6'h05: rdata <= tick_count;
            6'h06: rdata <= {24'h0, inputs};
            6'h07: rdata <= scratch;
            default: rdata <= 32'hDEAD_BEEF;
        endcase
    end
endmodule
