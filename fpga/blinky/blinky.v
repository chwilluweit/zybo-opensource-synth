// Schritt 1: reine FPGA-Logik ohne ARM.
//   sw[1:0] = Muster (Binärzähler, Lauflicht, Pingpong, alle blinken)
//   sw[3:2] = Geschwindigkeit
//   btn[n]  = LED n gedrückt halten -> leuchtet dauerhaft
`default_nettype none

module blinky (
    input  wire       clk,   // 125 MHz
    input  wire [3:0] sw,
    input  wire [3:0] btn,
    output wire [3:0] led
);
    // Eingänge auf den Takt synchronisieren
    reg [3:0] sw_s1 = 0, sw_s2 = 0, btn_s1 = 0, btn_s2 = 0;
    always @(posedge clk) begin
        sw_s1  <= sw;  sw_s2  <= sw_s1;
        btn_s1 <= btn; btn_s2 <= btn_s1;
    end

    // Freilaufender Zähler; aus ihm wird der "Tick" für das Muster abgeleitet
    reg [27:0] count = 0;
    always @(posedge clk) count <= count + 1'b1;

    // Tick-Flanke auswählen: ~0,5 / 1 / 2 / 4 Hz
    wire [3:0] taps = {count[22], count[23], count[24], count[25]};
    wire       tap  = taps[sw_s2[3:2]];
    reg        tap_d = 0;
    always @(posedge clk) tap_d <= tap;
    wire       tick = tap & ~tap_d;

    reg [3:0] step = 0;
    always @(posedge clk) if (tick) step <= step + 1'b1;

    reg [3:0] pattern;
    always @* begin
        case (sw_s2[1:0])
            2'd0: pattern = step;                                   // Binärzähler
            2'd1: pattern = 4'b0001 << step[1:0];                   // Lauflicht
            2'd2: pattern = 4'b0001 << (step[2] ? 2'd3 - step[1:0]  // Pingpong
                                                : step[1:0]);
            default: pattern = {4{step[0]}};                        // alle blinken
        endcase
    end

    assign led = pattern | btn_s2;

    // Die PS7-Primitive muss in jedem Design stecken, das geladen wird,
    // während der ARM läuft. Sonst kann der PS beim Laden hängen bleiben.
    (* keep *) PS7 ps7_i ();
endmodule
