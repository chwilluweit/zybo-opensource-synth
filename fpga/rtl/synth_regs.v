// Register des Synthesizers (Basis 0x4000_0100).
//
//  Offset Name     Zugriff Bedeutung
//  0x100  SCTRL    RW      [1:0] Wellenform (0 Säge, 1 Rechteck, 2 Dreieck, 3 Puls)
//                          [8]   Codec-Stummschaltung aus (AC_MUTEN-Pin)
//  0x104  VOLUME   RW      [7:0] Gesamtlautstärke
//  0x108  ATTACK   RW      [23:0] Hüllkurvenschritt pro Sample (0 = sofort)
//  0x10C  DECAY    RW      [23:0]
//  0x110  SUSTAIN  RW      [15:0] Haltepegel
//  0x114  RELEASE  RW      [23:0]
//  0x118  CUTOFF   RW      [15:0] Tiefpass, 0xFFFF = offen
//  0x11C  STATUS   R       [3:0] aktive Stimmen, [31:8] Samples (Bit 8..31 des Zählers)
//  0x120 + 8*n  FREQn  RW  Phaseninkrement Stimme n = f * 2^32 / fs
//  0x124 + 8*n  GATEn  RW  [0] Taste gedrückt
//  0x140  I2C      RW      Diagnose und Bit-Bang-Ersatz für I2C zum Codec
//                          Lesen:  [0] SCL-Pin  [1] SDA-Pin  (Pegel am Pin)
//                                  [2] SCL_O [3] SDA_O [4] SCL_TN [5] SDA_TN (vom PS über EMIO,
//                                  TN = 1: PS treibt die Leitung)
//                                  [18:16] wie geschrieben
//                          Schreiben: [16] 1 = Pins vom AXI steuern statt vom PS
//                                     [17] SCL auf low ziehen  [18] SDA auf low ziehen
`default_nettype none

module synth_regs (
    input  wire         clk,
    input  wire         rst_n,
    input  wire [11:0]  waddr,
    input  wire         wr,
    input  wire [31:0]  wdata,
    input  wire [11:0]  raddr,
    output reg  [31:0]  rdata,

    output reg  [31:0]  sctrl,
    output reg  [7:0]   volume,
    output reg  [23:0]  attack,
    output reg  [23:0]  decay,
    output reg  [15:0]  sustain,
    output reg  [23:0]  release_,
    output reg  [15:0]  cutoff,
    output reg  [127:0] phase_inc,
    output reg  [3:0]   gate,
    output reg  [2:0]   i2c_bb,
    input  wire [5:0]   i2c_status,
    input  wire [3:0]   active,
    input  wire [31:0]  sample_count
);
    integer n;
    always @(posedge clk) begin
        if (!rst_n) begin
            sctrl     <= 32'h0000_0100;  // Säge, Codec nicht stumm
            volume    <= 8'd128;
            attack    <= 24'd20000;      // ~17 ms
            decay     <= 24'd2000;       // ~170 ms
            sustain   <= 16'hA000;
            release_  <= 24'd1000;       // ~340 ms
            cutoff    <= 16'hFFFF;
            phase_inc <= 0;
            gate      <= 0;
            i2c_bb    <= 0;
        end else if (wr && waddr[8]) begin
            case (waddr[7:2])
                6'h00: sctrl    <= wdata;
                6'h01: volume   <= wdata[7:0];
                6'h02: attack   <= wdata[23:0];
                6'h03: decay    <= wdata[23:0];
                6'h04: sustain  <= wdata[15:0];
                6'h05: release_ <= wdata[23:0];
                6'h06: cutoff   <= wdata[15:0];
                6'h10: i2c_bb   <= wdata[18:16];
                default: ;
            endcase
            for (n = 0; n < 4; n = n + 1) begin
                if (waddr[7:0] == 8'h20 + 8*n) phase_inc[n*32 +: 32] <= wdata;
                if (waddr[7:0] == 8'h24 + 8*n) gate[n]               <= wdata[0];
            end
        end
    end

    always @(posedge clk) begin
        case (raddr[7:0])
            8'h00: rdata <= sctrl;
            8'h04: rdata <= {24'h0, volume};
            8'h08: rdata <= {8'h0, attack};
            8'h0C: rdata <= {8'h0, decay};
            8'h10: rdata <= {16'h0, sustain};
            8'h14: rdata <= {8'h0, release_};
            8'h18: rdata <= {16'h0, cutoff};
            8'h1C: rdata <= {sample_count[31:8], 4'h0, active};
            8'h20: rdata <= phase_inc[31:0];
            8'h24: rdata <= {31'h0, gate[0]};
            8'h28: rdata <= phase_inc[63:32];
            8'h2C: rdata <= {31'h0, gate[1]};
            8'h30: rdata <= phase_inc[95:64];
            8'h34: rdata <= {31'h0, gate[2]};
            8'h38: rdata <= phase_inc[127:96];
            8'h3C: rdata <= {31'h0, gate[3]};
            8'h40: rdata <= {13'h0, i2c_bb, 10'h0, i2c_status};
            default: rdata <= 32'hDEAD_BEEF;
        endcase
    end
endmodule
