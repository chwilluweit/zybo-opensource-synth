# Oberste Ebene. Vorher die Toolchain aktivieren:
#     source /opt/openxc7/export.sh

.PHONY: all blinky program-blinky clean

all: blinky

blinky:
	$(MAKE) -C fpga/blinky

program-blinky:
	$(MAKE) -C fpga/blinky program

clean:
	$(MAKE) -C fpga/blinky clean
