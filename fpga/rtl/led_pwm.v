// Core 3: Vier PWM-Kanäle für die LEDs, 8 Bit Helligkeit pro Kanal.
// ~390 kHz PWM-Frequenz bei 100 MHz, flimmerfrei.
`default_nettype none

module led_pwm (
    input  wire        clk,
    input  wire [3:0]  enable,      // welche LEDs an sind
    input  wire [31:0] brightness,  // 4 x 8 Bit, LED0 in [7:0]
    output reg  [3:0]  led
);
    reg [7:0] cnt = 0;
    always @(posedge clk) cnt <= cnt + 1'b1;

    integer i;
    always @(posedge clk)
        for (i = 0; i < 4; i = i + 1)
            led[i] <= enable[i] && (cnt < brightness[i*8 +: 8] || brightness[i*8 +: 8] == 8'hff);
endmodule
