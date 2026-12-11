#!/usr/bin/env bash
# Baut die openXC7-Toolchain (Yosys, nextpnr mit Xilinx-Backend, Project X-Ray,
# fpga-as) aus den Quellen und installiert sie nach $INSTALL_PREFIX.
#
# Getestet auf Debian/Ubuntu. Braucht sudo nur für apt-get.
# Dauer: je nach Rechner 30 bis 90 Minuten.
#
# Deine bestehende Gatemate-Toolchain bleibt unberührt: Alles landet in einem
# eigenen Verzeichnis und ist erst nach "source $INSTALL_PREFIX/export.sh" aktiv.
set -euo pipefail

INSTALL_PREFIX=${INSTALL_PREFIX:-/opt/openxc7}
JOBS=${JOBS:-$(nproc)}
BUILD_DIR=${BUILD_DIR:-$HOME/.cache/openxc7-build}

# Festgenagelter Stand des Installers, mit dem dieses Repo getestet wurde.
INSTALLER_REPO=https://github.com/openXC7/toolchain-installer.git
INSTALLER_REV=b33bbfd9191a2812c4a0203d00c641c9c10d06c5

mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"
if [ ! -d toolchain-installer ]; then
    git clone "$INSTALLER_REPO"
fi
git -C toolchain-installer fetch --quiet origin
git -C toolchain-installer checkout --quiet "$INSTALLER_REV"

if [ ! -w "$(dirname "$INSTALL_PREFIX")" ] && [ ! -d "$INSTALL_PREFIX" ]; then
    echo "Lege $INSTALL_PREFIX mit sudo an und übergebe es an $USER ..."
    sudo mkdir -p "$INSTALL_PREFIX"
    sudo chown "$USER:" "$INSTALL_PREFIX"
fi

mkdir -p work
cd work
INSTALL_PREFIX="$INSTALL_PREFIX" JOBS="$JOBS" \
    bash ../toolchain-installer/toolchain-sources-builder.sh all

echo
echo "Fertig. Aktivieren mit:"
echo "    source $INSTALL_PREFIX/export.sh"
