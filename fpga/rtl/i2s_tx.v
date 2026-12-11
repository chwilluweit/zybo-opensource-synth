// I2S-Sender für den Audiocodec SSM2603 (Codec im Slave-Modus).
//
// Alle Takte werden aus clk = 100 MHz abgeleitet:
//   MCLK  = clk / 8    = 12,5 MHz    (Codec: Normalmodus 256 fs)
//   BCLK  = clk / 32   = 3,125 MHz   (64 Bit pro Frame)
//   LRCLK = clk / 2048 = 48,828 kHz  (Abtastrate)
// Der Codec ist für 12,288 MHz / 48 kHz konfiguriert. Mit 12,5 MHz läuft
// alles um 1,7 % schneller, das Verhältnis MCLK/fs = 256 stimmt aber.
`default_nettype none

module i2s_tx (
    input  wire               clk,
    input  wire               rst_n,
    input  wire signed [15:0] left,
    input  wire signed [15:0] right,
    output reg                sample_req,  // 1 Takt: neues Sample berechnen
    output reg                mclk,
    output reg                bclk,
    output reg                lrclk,
    output reg                sdata
);
    reg [10:0] cnt;
    reg [15:0] l_q, r_q;

    always @(posedge clk) begin
        if (!rst_n) cnt <= 0;
        else        cnt <= cnt + 1'b1;
    end

    // Sample am Frame-Ende übernehmen, neues anfordern
    always @(posedge clk) begin
        sample_req <= rst_n && (cnt == 11'd0);
        if (!rst_n) begin
            l_q <= 0;
            r_q <= 0;
        end else if (cnt == 11'd2047) begin
            l_q <= left;
            r_q <= right;
        end
    end

    // Position im halben Frame: 0 = I2S-Verzögerungsbit, 1..16 = MSB..LSB
    wire [4:0] pos  = cnt[9:5];
    wire [15:0] word = cnt[10] ? r_q : l_q;
    wire       bit_ = (pos >= 5'd1 && pos <= 5'd16) ? word[5'd16 - pos] : 1'b0;

    // Alle Ausgänge registriert, damit sie gleich verzögert sind.
    // BCLK fällt bei cnt[4:0] = 0, dort wechseln LRCLK und Daten.
    always @(posedge clk) begin
        mclk  <= cnt[2];
        bclk  <= cnt[4];
        lrclk <= cnt[10];
        sdata <= bit_;
    end
endmodule
