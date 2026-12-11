# Zybo Open-Source-Synth

Wie weit kommt man auf einem Zynq-7010 ganz ohne Vivado? Dieses Repo baut
Schritt für Schritt ein Demo für das **originale Digilent Zybo**
(Rückseite: PB200-279 REV B, Chip xc7z010clg400-1):

| Schritt | Inhalt | Status |
|---|---|---|
| 1 | openXC7-Toolchain, LED-Muster aus reiner FPGA-Logik | gebaut, auf Hardware ungetestet |
| 2 | Minimales Linux (Buildroot, U-Boot SPL), SSH über RJ45 | geschrieben, auf Hardware ungetestet |
| 3 | AXI-Lite-Cores im FPGA, gesteuert von einem Linux-Programm | geschrieben, simuliert, auf Hardware ungetestet |
| 4 | Synthesizer im FPGA, Audiocodec SSM2603, Weboberfläche | geschrieben, simuliert, auf Hardware ungetestet |

Verwendete Open-Source-Werkzeuge: [Yosys](https://github.com/YosysHQ/yosys),
[openXC7/nextpnr](https://github.com/openXC7/nextpnr),
[Project X-Ray](https://github.com/openXC7/prjxray),
[fpga-assembler](https://github.com/lromor/fpga-assembler),
[openFPGALoader](https://github.com/trabucayre/openFPGALoader).

## Schnellstart

```bash
./scripts/setup-openxc7.sh          # einmalig, dauert eine Weile
source /opt/openxc7/export.sh
make blinky                         # erzeugt fpga/blinky/blinky.bit
make program-blinky                 # lädt per JTAG über das USB-Kabel

make synth                          # Synthesizer (Schritt 4)
make linux                          # SD-Karten-Image mit Buildroot
# SD-Karte schreiben, booten, dann im Browser: http://zybo.local/
```

Details: [Schritt 1](docs/01-toolchain-und-blinky.md), [Schritt 2](docs/02-linux.md), [Schritt 3](docs/03-axi.md), [Schritt 4](docs/04-synth.md)

## Aufbau

```
scripts/            Setup-Skripte
fpga/common/        gemeinsames Makefile für den openXC7-Ablauf
fpga/constraints/   Pinbelegung des Zybo (Referenz)
fpga/blinky/        Schritt 1
fpga/axi_demo/      Schritt 3: Top-Level mit PS7 und AXI
fpga/synth/         Schritt 4: Synthesizer-Top-Level
fpga/rtl/           gemeinsame Verilog-Cores
fpga/sim/           Testbenches (Icarus Verilog)
linux/              Buildroot-Erweiterung (Schritt 2 und 3)
sw/                 Programme für das Linux auf dem ARM
docs/               Anleitungen pro Schritt
```

## Lizenz

MIT, siehe [LICENSE](LICENSE). `fpga/common/openXC7.mk` stammt aus
openXC7/demo-projects und steht unter BSD-3-Clause.
