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
if ! INSTALL_PREFIX="$INSTALL_PREFIX" JOBS="$JOBS" \
    bash ../toolchain-installer/toolchain-sources-builder.sh all; then
    # Der letzte Teil, fpga-as, wird mit Bazel gebaut und lädt dafür Module
    # aus dem Netz. Scheitert nur dieser Teil, reichen die übrigen Werkzeuge:
    # Das Makefile weicht dann auf fasm2frames + xc7frames2bit aus.
    if [ -x "$INSTALL_PREFIX/bin/nextpnr-xilinx" ] && [ -x "$INSTALL_PREFIX/bin/xc7frames2bit" ]; then
        echo
        echo "WARNUNG: Der Build ist zum Schluss gescheitert (vermutlich fpga-as)."
        echo "Yosys, nextpnr und Project X-Ray sind installiert, das reicht zum Bauen."
        if [ ! -f "$INSTALL_PREFIX/export.sh" ]; then
            cat > "$INSTALL_PREFIX/export.sh" <<EOT
export PATH="$INSTALL_PREFIX/venv/bin:$INSTALL_PREFIX/bin:\$PATH"
export NEXTPNR_XILINX_DIR="$INSTALL_PREFIX"
export NEXTPNR_XILINX_PYTHON_DIR="$INSTALL_PREFIX/lib/python"
export PRJXRAY_DB_DIR="$INSTALL_PREFIX/share/nextpnr/prjxray-db"
EOT
        fi
    else
        echo "FEHLER: Der Toolchain-Build ist gescheitert, siehe Ausgabe oben." >&2
        exit 1
    fi
fi

echo
echo "Fertig. Aktivieren mit:"
echo "    source $INSTALL_PREFIX/export.sh"
