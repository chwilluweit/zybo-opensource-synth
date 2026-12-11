#!/bin/sh
set -e
# U-Boot lädt "system.dtb". Wir verlinken direkt auf unseren Devicetree
# (fester Name statt "make printvars", das bei O=... nichts liefert).
DTB=zynq-zybo-synth.dtb
if [ ! -f "${BINARIES_DIR}/${DTB}" ]; then
    DTB=$(cd "${BINARIES_DIR}" && ls *.dtb 2>/dev/null | grep -v '^system.dtb$' | head -n1)
fi
[ -n "${DTB}" ] || { echo "post-image: kein Devicetree in ${BINARIES_DIR}" >&2; exit 1; }
ln -fs "${DTB}" "${BINARIES_DIR}/system.dtb"
echo "post-image: system.dtb -> ${DTB}"

BOARD_DIR="$(dirname "$0")"
support/scripts/genimage.sh -c "${BOARD_DIR}/genimage.cfg"
