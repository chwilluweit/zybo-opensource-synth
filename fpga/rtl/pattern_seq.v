// Core 2: Mustergenerator. Geht bei jedem Tick von Core 1 einen Schritt
// weiter und erzeugt daraus ein 4-Bit-LED-Muster.
`default_nettype none

module pattern_seq (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       tick,
    input  wire [1:0] mode,     // 0 Zähler, 1 Lauflicht, 2 Pingpong, 3 Blinken
    output reg  [3:0] pattern
);
    reg [3:0] step;
    always @(posedge clk)
        if (!rst_n)    step <= 0;
        else if (tick) step <= step + 1'b1;

    always @(posedge clk) begin
        case (mode)
            2'd0: pattern <= step;
            2'd1: pattern <= 4'b0001 << step[1:0];
            2'd2: pattern <= 4'b0001 << (step[2] ? 2'd3 - step[1:0] : step[1:0]);
            default: pattern <= {4{step[0]}};
        endcase
    end
endmodule
