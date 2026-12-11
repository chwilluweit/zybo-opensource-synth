// Testbench: Synthesizer + I2S. Spielt einen Akkord, dekodiert den
// I2S-Datenstrom wie der Codec und schreibt die Samples nach synth.txt.
// Ausführen: make -C fpga/sim synth   (danach: python3 txt2wav.py)
`timescale 1ns/1ps
`default_nettype none

module tb_synth;
    reg clk = 0; always #5 clk = ~clk;
    reg rst_n = 0;

    localparam real FS = 100.0e6 / 2048.0;
    function [31:0] inc(input real f);
        inc = $rtoi(f * 4294967296.0 / FS);
    endfunction

    reg [127:0] phase_inc = 0;
    reg [3:0]   gate = 0;
    wire signed [15:0] sample;
    wire [3:0] active;
    wire sample_req, mclk, bclk, lrclk, sdata;

    synth_core synth (
        .clk(clk), .rst_n(rst_n), .sample_req(sample_req),
        .phase_inc(phase_inc), .gate(gate), .wave(2'd0),
        .attack(24'd20000), .decay(24'd20000), .sustain(16'h8000), .release_(24'd5000),
        .volume(8'd200), .cutoff(16'h4000),
        .sample(sample), .active(active));

    i2s_tx i2s (.clk(clk), .rst_n(rst_n), .left(sample), .right(sample),
        .sample_req(sample_req), .mclk(mclk), .bclk(bclk), .lrclk(lrclk), .sdata(sdata));

    // I2S-Empfänger wie im Codec: Daten bei steigender BCLK,
    // MSB eine BCLK nach dem LRCLK-Wechsel
    reg bclk_d = 0, lr_d = 0;
    integer bitn = 99;
    reg [15:0] shreg = 0;
    integer f, nsamp = 0, maxabs = 0, v;
    always @(posedge clk) begin
        bclk_d <= bclk;
        if (bclk && !bclk_d) begin
            if (lrclk != lr_d) bitn = 0; else bitn = bitn + 1;
            lr_d <= lrclk;
            if (bitn >= 1 && bitn <= 16) shreg = {shreg[14:0], sdata};
            if (bitn == 16 && lrclk == 0) begin
                v = $signed(shreg);
                $fwrite(f, "%0d\n", v);
                nsamp = nsamp + 1;
                if (v < 0) v = -v;
                if (v > maxabs) maxabs = v;
            end
        end
    end

    initial begin
        f = $fopen("synth.txt", "w");
        repeat (10) @(posedge clk); rst_n <= 1;
        // A-Dur-Akkord: A3, C#4, E4
        phase_inc[ 0 +: 32] = inc(220.0);
        phase_inc[32 +: 32] = inc(277.18);
        phase_inc[64 +: 32] = inc(329.63);
        gate = 4'b0111;
        #(60_000_000);                 // 60 ms halten
        if (active !== 4'b0111) $display("FEHLER: aktive Stimmen %b", active);
        else $display("ok     3 Stimmen aktiv");
        gate = 4'b0000;
        #(40_000_000);                 // 40 ms Ausklingen
        $fclose(f);
        $display("%0d Samples, Spitzenwert %0d", nsamp, maxabs);
        if (nsamp > 4500 && maxabs > 2000 && maxabs < 32000 && active == 0)
            $display("ALLE TESTS BESTANDEN");
        else
            $display("FEHLER (aktiv=%b)", active);
        $finish;
    end
endmodule
