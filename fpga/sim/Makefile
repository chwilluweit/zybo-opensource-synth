RTL = ../rtl/axi3_lite_slave.v ../rtl/zybo_regs.v ../rtl/tick_gen.v \
      ../rtl/pattern_seq.v ../rtl/led_pwm.v

.PHONY: all
all: tb_axi_regs.vvp
	vvp -n $<

tb_axi_regs.vvp: tb_axi_regs.v $(RTL)
	iverilog -g2012 -o $@ $^

clean:
	rm -f *.vvp *.vcd
