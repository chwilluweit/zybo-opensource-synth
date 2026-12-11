# Schritt 3: ARM und FPGA über AXI

Ziel: Ein Linux-Programm auf dem ARM liest und schreibt Register im FPGA.
Drei kleine Cores im FPGA arbeiten zusammen und steuern die LEDs.

## Aufbau

```
 ARM / Linux                     FPGA (PL)
 ───────────                     ─────────
 zybo-ctl ──/dev/uio0──► M_AXI_GP0 ──► axi3_lite_slave ──► zybo_regs
                         (PS7)                                 │
                                       ┌───────────────────────┘
                                       ▼
            tick_gen (Core 1) ──tick──► pattern_seq (Core 2) ──► led_pwm (Core 3) ──► LEDs
```

| Datei | Inhalt |
|---|---|
| `fpga/axi_demo/axi_demo.v` | Top-Level, PS7-Primitive mit M_AXI_GP0, FCLK0 (100 MHz) |
| `fpga/rtl/axi3_lite_slave.v` | AXI3-Slave für Einzelzugriffe. Gibt die IDs zurück, die der Zynq-GP-Port erwartet |
| `fpga/rtl/zybo_regs.v` | Registerblock, Tabelle siehe unten |
| `fpga/rtl/tick_gen.v` | Core 1: programmierbarer Taktteiler |
| `fpga/rtl/pattern_seq.v` | Core 2: LED-Muster, das bei jedem Tick von Core 1 weiterläuft |
| `fpga/rtl/led_pwm.v` | Core 3: Helligkeit per PWM |
| `fpga/sim/tb_axi_regs.v` | Testbench mit AXI-Zugriffen wie vom PS |
| `sw/zybo-ctl/zybo-ctl.c` | Linux-Programm |
| `linux/board/zybo/dts/xilinx/zynq-zybo-synth.dts` | Devicetree mit dem Registerblock als UIO-Gerät |

### Register (Basis 0x4000_0000)

| Offset | Name | Zugriff | Bedeutung |
|---|---|---|---|
| 0x00 | ID | R | `0x5A59424F` („ZYBO“) |
| 0x04 | CTRL | RW | Bit 0: 1 = Mustergenerator, 0 = Handbetrieb. Bits 2:1: Muster |
| 0x08 | LED | RW | LED-Wert im Handbetrieb |
| 0x0C | BRIGHT | RW | Helligkeit, 4 × 8 Bit |
| 0x10 | DIV | RW | Tick-Periode in Takten (100 MHz) |
| 0x14 | TICKS | R | Ticks seit Reset |
| 0x18 | INPUT | R | Bits 3:0 Schalter, Bits 7:4 Taster |
| 0x1C | SCRATCH | RW | frei |

## Bauen

```bash
source /opt/openxc7/export.sh
make sim          # optional, braucht: sudo apt install iverilog
make axi_demo     # erzeugt fpga/axi_demo/axi_demo.bit und axi_demo.bin
make linux        # nimmt axi_demo.bin als /lib/firmware/zybo_pl.bin mit ins Image
```

Wenn das Linux aus Schritt 2 schon läuft, reicht es, nur den Bitstream zu
kopieren:

```bash
scp fpga/axi_demo/axi_demo.bin root@zybo.local:/lib/firmware/zybo_pl.bin
ssh root@zybo.local fpga-load /lib/firmware/zybo_pl.bin
```

`zybo-ctl` und der neue Devicetree kommen aber nur mit einem neuen Image
auf die Karte, also mit `make linux` und neu schreiben.

## Ausprobieren

Nach dem Booten läuft sofort ein Lauflicht, das S30fpga geladen hat. Hast du
schon `make synth` gebaut, kommt stattdessen der Synth-Bitstream aus Schritt 4
ins Image. Er enthält dieselben Register, nur zeigen die LEDs dann die aktiven
Stimmen an, bis du mit `zybo-ctl pattern` oder `zybo-ctl led` umschaltest. Dann:

```
# zybo-ctl info
ID       0x5a59424f
CTRL     0x00000003  (Mustergenerator, Muster Lauflicht)
...
# zybo-ctl speed 10            # 10 Schritte pro Sekunde
# zybo-ctl pattern 2           # Pingpong
# zybo-ctl bright 16           # gedimmt
# zybo-ctl bright 255 64 16 4  # Helligkeitsverlauf
# zybo-ctl led 9               # Handbetrieb: LED0 und LED3
# zybo-ctl watch               # Schalter und Taster drücken, Strg+C beendet
```

## Wichtig: Kein Zugriff ohne Bitstream

Liest der ARM von 0x4000_0000, solange keine passende Logik in der PL
geladen ist, bleibt der Bus hängen und das System friert ein. `zybo-ctl`
prüft deshalb vorher den Status des FPGA-Managers und das ID-Register.

## Was hier schon getestet ist und was nicht

- Getestet: Die Simulation (`make sim`) besteht alle Prüfungen, darunter
  Lesen, Schreiben, AW und W zeitversetzt, ID-Rückgabe, Zählen von Core 1
  und LEDs im Handbetrieb. Der Bitstream baut mit openXC7 und schafft laut
  nextpnr etwa 140 MHz bei geforderten 100 MHz. `zybo-ctl` kompiliert für
  ARM. Der Devicetree kompiliert mit dem Kernel.
- Nicht getestet: der Lauf auf echter Hardware.
