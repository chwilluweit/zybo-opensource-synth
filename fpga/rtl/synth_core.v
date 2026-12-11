// Synthesizer: 4 Stimmen, Mischer, Lautstärke, einpoliger Tiefpass.
// Läuft einmal pro Sample (sample_req vom I2S-Sender).
`default_nettype none

module synth_core (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               sample_req,
    input  wire [127:0]       phase_inc,   // 4 x 32 Bit
    input  wire [3:0]         gate,
    input  wire [1:0]         wave,
    input  wire [23:0]        attack,
    input  wire [23:0]        decay,
    input  wire [15:0]        sustain,
    input  wire [23:0]        release_,
    input  wire [7:0]         volume,
    input  wire [15:0]        cutoff,      // 0 = zu, 0xFFFF = offen
    output reg  signed [15:0] sample,
    output wire [3:0]         active
);
    wire signed [15:0] v_out [0:3];

    genvar i;
    generate for (i = 0; i < 4; i = i + 1) begin : voice
        synth_voice v (
            .clk(clk), .rst_n(rst_n), .step(sample_req),
            .phase_inc(phase_inc[i*32 +: 32]), .gate(gate[i]), .wave(wave),
            .attack(attack), .decay(decay), .sustain(sustain), .release_(release_),
            .out(v_out[i]), .active(active[i]));
    end endgenerate

    // Ablauf nach sample_req (Takt 0):
    //  2: Stimmen fertig  3: Summe  4: Lautstärke  5: Filterprodukt  6: Filter  7: Ausgang
    // Ausgang = Summe / 4: vier Stimmen mit vollem Pegel und Lautstärke 255
    // ergeben gerade Vollaussteuerung.
    reg [7:0] t;
    always @(posedge clk) t <= rst_n ? {t[6:0], sample_req} : 8'h00;

    reg signed [17:0] mix;
    reg signed [17:0] scaled;
    reg signed [17:0] y;          // Filterzustand
    reg signed [36:0] fprod;
    wire signed [26:0] vprod = mix * $signed({1'b0, volume});
    wire signed [18:0] diff  = scaled - y;

    always @(posedge clk) begin
        if (!rst_n) begin
            mix    <= 0;
            scaled <= 0;
            fprod  <= 0;
            y      <= 0;
            sample <= 0;
        end else begin
            if (t[2]) mix    <= v_out[0] + v_out[1] + v_out[2] + v_out[3];
            if (t[3]) scaled <= vprod >>> 8;
            if (t[4]) fprod  <= diff * $signed({1'b0, cutoff, 1'b1});
            if (t[5]) y      <= y + (fprod >>> 17);
            if (t[6]) begin
                // 4 Stimmen mit vollem Pegel passen genau in y / 4
                if ((y >>> 2) > 18'sd32767)       sample <= 16'sd32767;
                else if ((y >>> 2) < -18'sd32768) sample <= -16'sd32768;
                else                              sample <= y[17:2];
            end
        end
    end
endmodule
