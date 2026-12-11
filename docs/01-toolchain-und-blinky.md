# Schritt 1: Toolchain und Blinky

Ziel: Ein Bitstream, der komplett mit Open-Source-Werkzeugen gebaut ist, lässt
die vier LEDs am Zybo blinken. Der ARM-Teil (PS) spielt hier noch keine Rolle.

## 1. Toolchain installieren

```bash
./scripts/setup-openxc7.sh
```

Das Skript holt den openXC7 `toolchain-installer` in einem festen Stand und
baut damit nach `/opt/openxc7`:

- **Yosys** (Synthese). Es ist eine eigene Version, unabhängig von deiner
  Gatemate-Installation.
- **nextpnr-xilinx** (Place & Route). Gemeint ist das openXC7-Backend, nicht
  `nextpnr-himbaechel` für Gatemate.
- **Project X-Ray-Datenbank** (Beschreibung des Bitstream-Formats)
- **fpga-as** (macht aus dem Place-&-Route-Ergebnis den `.bit`)

Ein anderes Ziel geht mit `INSTALL_PREFIX=$HOME/opt/openxc7 ./scripts/setup-openxc7.sh`.

Das Makefile findet die Toolchain unter `/opt/openxc7` von selbst. Ein
`source /opt/openxc7/export.sh` brauchst du nur, wenn du die Werkzeuge
außerhalb von `make` aufrufen willst. Liegt die Toolchain woanders, gib den
Pfad mit: `make blinky OPENXC7_PREFIX=$HOME/opt/openxc7`.

Prüfen, ob die Installation fertig ist:

```bash
ls /opt/openxc7/bin/nextpnr-xilinx /opt/openxc7/bin/yosys
```

openFPGALoader hast du schon. Die Version aus Debian 13 reicht aus.

## 2. Bauen

```bash
make blinky
```

Was dabei passiert (siehe `fpga/common/openXC7.mk`):

1. **Chip-Datenbank** `build/chipdb/xc7z010clg400.bin`. Sie wird nur beim
   ersten Mal erzeugt und dauert ein paar Minuten.
2. `yosys … synth_xilinx` → `blinky.json`
3. `nextpnr-xilinx` → `blinky.fasm`
4. `fpga-as` → `blinky.bit`. Fehlt `fpga-as`, nimmt das Makefile automatisch
   den älteren Weg `fasm2frames` + `xc7frames2bit`. Das Ergebnis ist dasselbe.

Ein Durchlauf dauert beim ersten Mal ein paar Minuten wegen der Chip-Datenbank,
danach unter einer Minute. Der Takt ist mit 125 MHz eingetragen, der Blinky
schafft laut nextpnr etwa 370 MHz.

## 3. Aufs Board laden

1. Jumper **JP5** (Boot-Modus) auf **JTAG** stecken.
2. Board per USB (PROG/UART) anschließen und einschalten.
3. Den Bitstream laden:

```bash
make program-blinky
```

Falls openFPGALoader das Board nicht findet, probier es mit dem Kabel direkt:
`openFPGALoader -c digilent fpga/blinky/blinky.bit`. Unter Linux braucht der
FTDI-Chip Zugriffsrechte über die udev-Regeln. Wenn du mit openFPGALoader schon
dein Gatemate-Board programmierst, sind die vermutlich schon eingerichtet.

## 4. Was du sehen solltest

| Schalter | Wirkung |
|---|---|
| SW0, SW1 | Muster: Binärzähler, Lauflicht, Pingpong, alle blinken |
| SW2, SW3 | Geschwindigkeit, etwa 0,5 bis 4 Schritte pro Sekunde |
| BTN0 bis BTN3 | Die zugehörige LED leuchtet, solange der Taster gedrückt ist |

## Hinweis zur PS7-Primitive

`blinky.v` instanziiert eine leere `PS7`. Für das reine JTAG-Laden ist sie
nicht nötig. Sobald Linux läuft und den Bitstream selbst lädt (Schritt 2),
kann der PS aber ohne diese Primitive hängen bleiben. Deshalb ist sie von
Anfang an dabei.
