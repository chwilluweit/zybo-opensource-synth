#!/bin/sh
# genimage sucht extlinux.conf im Images-Verzeichnis
BOARD_DIR="$(dirname "$0")"
install -m 0644 -D "${BOARD_DIR}/extlinux.conf" "${BINARIES_DIR}/extlinux.conf"

# Falls schon gebaut: FPGA-Bitstream aus fpga/axi_demo mit ins Image nehmen.
# /etc/init.d/S30fpga lädt ihn beim Start.
PL_BIN="${BR2_EXTERNAL_ZYBO_PATH}/../fpga/axi_demo/axi_demo.bin"
if [ -f "${PL_BIN}" ]; then
    install -m 0644 -D "${PL_BIN}" "${TARGET_DIR}/lib/firmware/zybo_pl.bin"
    echo "post-build: ${PL_BIN} -> /lib/firmware/zybo_pl.bin"
else
    echo "post-build: kein FPGA-Bitstream gefunden (erst 'make axi_demo')"
fi
