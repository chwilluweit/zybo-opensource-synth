FAMILY  = zynq7
PART    = xc7z010clg400-1
BOARD   = zybo_z7_10
PROJECT = synth_top
ADDITIONAL_SOURCES = ../rtl/axi3_lite_slave.v ../rtl/zybo_regs.v \
                     ../rtl/tick_gen.v ../rtl/pattern_seq.v ../rtl/led_pwm.v \
                     ../rtl/synth_regs.v ../rtl/synth_core.v ../rtl/synth_voice.v \
                     ../rtl/i2s_tx.v

include ../common/openXC7.mk

# Für Linux: byte-getauschtes .bin für den FPGA-Manager
${PROJECT}.bin: ${PROJECT}.bit
	python3 ../../scripts/bit2bin.py $< $@

all: ${PROJECT}.bin
