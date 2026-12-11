// Core 1: Taktteiler. Erzeugt alle DIV Takte einen Tick und zählt die Ticks.
`default_nettype none

module tick_gen (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [31:0] div,       // Periode in Takten (0 oder 1 = jeder Takt)
    output reg         tick,
    output reg  [31:0] tick_count
);
    reg [31:0] cnt;
    always @(posedge clk) begin
        tick <= 1'b0;
        if (!rst_n) begin
            cnt        <= 0;
            tick_count <= 0;
        end else if (cnt + 1 >= div) begin
            cnt        <= 0;
            tick       <= 1'b1;
            tick_count <= tick_count + 1'b1;
        end else begin
            cnt <= cnt + 1'b1;
        end
    end
endmodule
