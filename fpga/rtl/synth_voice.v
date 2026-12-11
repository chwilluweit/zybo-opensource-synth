// Eine Synthesizer-Stimme: Phasenakkumulator, Wellenform, ADSR-Hüllkurve.
// Rechnet einmal pro Sample (step = 1 für einen Takt).
`default_nettype none

module synth_voice (
    input  wire               clk,
    input  wire               rst_n,
    input  wire               step,
    input  wire [31:0]        phase_inc,
    input  wire               gate,
    input  wire [1:0]         wave,      // 0 Säge, 1 Rechteck, 2 Dreieck, 3 Puls 25 %
    input  wire [23:0]        attack,    // Hüllkurven-Schritte pro Sample, 0 = sofort
    input  wire [23:0]        decay,
    input  wire [15:0]        sustain,
    input  wire [23:0]        release_,
    output reg  signed [15:0] out,       // gültig zwei Takte nach step
    output wire               active
);
    localparam [24:0] ENV_MAX = 25'h0FF_FFFF;
    localparam IDLE = 3'd0, ATT = 3'd1, DEC = 3'd2, SUS = 3'd3, REL = 3'd4;

    reg [31:0] phase;
    reg [2:0]  state;
    reg [24:0] env;      // 0 .. 0xFFFFFF, ein Bit Reserve für Überlauf
    reg        gate_q;

    assign active = (state != IDLE);

    wire [24:0] sus_level = {1'b0, sustain, 8'h00};

    always @(posedge clk) begin
        if (!rst_n) begin
            phase  <= 0;
            state  <= IDLE;
            env    <= 0;
            gate_q <= 0;
        end else if (step) begin
            phase  <= phase + phase_inc;
            gate_q <= gate;
            if (gate && !gate_q)
                state <= ATT;
            else if (!gate && state != IDLE && state != REL)
                state <= REL;
            else case (state)
                ATT: if (attack == 0 || env + attack >= ENV_MAX) begin env <= ENV_MAX; state <= DEC; end
                     else env <= env + attack;
                DEC: if (decay == 0 || env <= sus_level + decay) begin env <= sus_level; state <= SUS; end
                     else env <= env - decay;
                SUS: env <= sus_level;
                REL: if (release_ == 0 || env <= {1'b0, release_}) begin env <= 0; state <= IDLE; end
                     else env <= env - release_;
                default: env <= 0;
            endcase
        end
    end

    // Wellenform aus den oberen 16 Bit der Phase
    wire [15:0] p = phase[31:16];
    reg signed [15:0] w;
    always @* begin
        case (wave)
            2'd0: w = {~p[15], p[14:0]};                                  // Säge
            2'd1: w = p[15] ? -16'sd20000 : 16'sd20000;                   // Rechteck
            2'd2: w = {(p[15] ? ~p[14:0] : p[14:0]), 1'b0} ^ 16'h8000;    // Dreieck
            default: w = (p[15:14] == 2'b00) ? 16'sd20000 : -16'sd20000;  // Puls
        endcase
    end

    // Wellenform x Hüllkurve, zwei Registerstufen
    reg signed [15:0] w_q;
    reg        [15:0] e_q;
    reg               step_d;
    wire signed [32:0] prod = w_q * $signed({1'b0, e_q});
    always @(posedge clk) begin
        step_d <= step && rst_n;
        if (!rst_n) begin
            w_q <= 0;
            e_q <= 0;
            out <= 0;
        end else if (step) begin
            w_q <= w;
            e_q <= env[23:8];
        end
        if (step_d)
            out <= prod[31:16];
    end
endmodule
