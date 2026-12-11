# Oberste Ebene.
#
# FPGA (vorher: source /opt/openxc7/export.sh):
#     make blinky            Bitstream bauen
#     make program-blinky    per JTAG laden (JP5 auf JTAG)
#
# Linux:
#     make linux             Buildroot holen und SD-Karten-Image bauen
#     make linux-menuconfig  Buildroot-Konfiguration ändern
#     make linux-savedefconfig  Änderungen nach linux/configs zurückschreiben

BUILDROOT_VERSION ?= 2026.11
BUILDROOT_DIR     := $(CURDIR)/build/buildroot
BR_OUT            := $(CURDIR)/build/br-zybo
BR_MAKE           := $(MAKE) -C $(BUILDROOT_DIR) O=$(BR_OUT) BR2_EXTERNAL=$(CURDIR)/linux

.PHONY: all blinky program-blinky linux linux-menuconfig linux-savedefconfig \
        linux-image-info clean

all: blinky

# ---------------- FPGA ----------------
blinky:
	$(MAKE) -C fpga/blinky

program-blinky:
	$(MAKE) -C fpga/blinky program

# ---------------- Linux ---------------
$(BUILDROOT_DIR)/Makefile:
	git clone --depth 1 -b $(BUILDROOT_VERSION) \
	    https://gitlab.com/buildroot.org/buildroot.git $(BUILDROOT_DIR)

$(BR_OUT)/.config: $(BUILDROOT_DIR)/Makefile linux/configs/zybo_defconfig
	$(BR_MAKE) zybo_defconfig

linux: $(BR_OUT)/.config
	$(BR_MAKE)
	@echo
	@echo "SD-Karten-Image: $(BR_OUT)/images/sdcard.img"

linux-menuconfig: $(BR_OUT)/.config
	$(BR_MAKE) menuconfig

linux-savedefconfig: $(BR_OUT)/.config
	$(BR_MAKE) savedefconfig BR2_DEFCONFIG=$(CURDIR)/linux/configs/zybo_defconfig

clean:
	$(MAKE) -C fpga/blinky clean
