RTL = ../rtl/axi3_lite_slave.v ../rtl/zybo_regs.v ../rtl/tick_gen.v \
      ../rtl/pattern_seq.v ../rtl/led_pwm.v
SYNTH_RTL = ../rtl/synth_core.v ../rtl/synth_voice.v ../rtl/i2s_tx.v

.PHONY: all axi synth
all: axi synth

axi: tb_axi_regs.vvp
	vvp -n $<

# Dauert etwa eine Minute (100 ms Audio bei 100 MHz)
synth: tb_synth.vvp
	vvp -n $<
	python3 txt2wav.py

tb_synth.vvp: tb_synth.v $(SYNTH_RTL)
	iverilog -g2012 -o $@ $^

tb_axi_regs.vvp: tb_axi_regs.v $(RTL)
	iverilog -g2012 -o $@ $^

clean:
	rm -f *.vvp *.vcd synth.txt synth.wav
