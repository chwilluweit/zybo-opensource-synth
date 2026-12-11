# Schritt 4: Synthesizer mit Weboberfläche

Ziel: Ein kleiner Synthesizer läuft im FPGA und gibt Ton über den Audiocodec
aus. Steuern kannst du ihn über eine Webseite, die das Linux auf dem ARM
ausliefert. Erreichbar ist sie über die RJ45-Buchse.

```
 Browser ──HTTP──► busybox httpd ──CGI──► zybo-synth ──/dev/uio0──► AXI ──► synth_regs
   (index.html)        (ARM)                                                  │
                                                                              ▼
              synth_core: 4 Stimmen (Säge/Rechteck/Dreieck/Puls, ADSR) ─► Mischer ─► Lautstärke ─► Tiefpass
                                                                              │
                                                                              ▼
                                                     i2s_tx ──MCLK/BCLK/LRCLK/DATA──► SSM2603 ──► Kopfhörer / Line-Out

 ARM I2C0 ──EMIO durch die PL──► ac_scl/ac_sda ──► SSM2603 (Konfiguration mit codec-init)
```

## Bauen und aufspielen

```bash
source /opt/openxc7/export.sh
make sim        # optional: beide Testbenches, erzeugt fpga/sim/synth.wav zum Anhören
make synth      # fpga/synth/synth_top.bit und .bin
make linux      # nimmt synth_top.bin als /lib/firmware/zybo_pl.bin mit ins Image
sudo dd if=build/br-zybo/images/sdcard.img of=/dev/sdX bs=4M conv=fsync status=progress
```

Kopfhörer oder Aktivboxen an die grüne Buchse **HPH OUT** stecken, Netzwerk
anschließen, booten. Beim Start passiert automatisch:

1. `S30fpga` lädt den Synth-Bitstream.
2. `S31codec` konfiguriert den Codec über I2C (`codec-init`).
3. `S90httpd` startet den Webserver auf Port 80 mit `/var/www` (eingestellt in `/etc/default/httpd`).

Dann im Browser: **http://zybo.local/**

## Bedienung

- Tastatur mit Maus, Finger oder PC-Tastatur (A W S E D F T G Z H U J K O L P,
  Y geht auch für Z). Bis zu vier Töne gleichzeitig. Bei einem fünften Ton
  wird der älteste abgelöst.
- Wellenform, Lautstärke, Filter und Hüllkurve (Attack, Decay, Sustain,
  Release) verändern den Klang sofort.
- Die vier LEDs zeigen, welche Stimmen gerade klingen.
- Die Statuszeile zeigt die gemessene Abtastrate. So siehst du, ob der
  I2S-Teil läuft, auch wenn nichts zu hören ist.

Von der Kommandozeile geht es auch:

```bash
zybo-synth play 440 1000           # 1 s Kammerton
zybo-synth set wave 1 cut 30 r 800
zybo-synth status
```

## Technische Details

| Datei | Inhalt |
|---|---|
| `fpga/synth/synth_top.v` | Top-Level: PS7 mit M_AXI_GP0 und I2C0 über EMIO, Registerdekoder |
| `fpga/rtl/synth_voice.v` | Stimme: 32-Bit-Phasenakkumulator, 4 Wellenformen, ADSR (24 Bit) |
| `fpga/rtl/synth_core.v` | 4 Stimmen, Mischer, Lautstärke, einpoliger Tiefpass (DSP48) |
| `fpga/rtl/i2s_tx.v` | I2S-Sender, Takte aus 100 MHz abgeleitet |
| `fpga/rtl/synth_regs.v` | Register ab 0x4000_0100 |
| `sw/zybo-synth/zybo-synth.c` | Kommandozeile und CGI in einem Programm |
| `linux/board/zybo/rootfs_overlay/var/www/index.html` | Weboberfläche, ohne externe Abhängigkeiten |
| `linux/board/zybo/rootfs_overlay/usr/sbin/codec-init` | Codec-Konfiguration mit `i2cset` |

**Takte:** Der Codec bekommt MCLK = 12,5 MHz (100 MHz / 8) statt der üblichen
12,288 MHz. Er läuft im Normalmodus mit 256 fs. Daraus ergibt sich eine
Abtastrate von 48,828 kHz statt 48 kHz. Das ist hörbar nicht von Belang und
spart eine PLL.

**Ressourcen (xc7z010):** etwa 2.550 LUTs (14 %), 1.120 Flipflops (3 %),
6 DSP48E1. Timing laut nextpnr: etwa 120 MHz bei geforderten 100 MHz.

**Weboberfläche ohne Board testen:** `zybo-synth` kennt einen Mock-Modus, der
die Register in eine Datei legt:

```bash
gcc -O2 -o /tmp/zybo-synth sw/zybo-synth/zybo-synth.c -lm
mkdir -p /tmp/www/cgi-bin && cp linux/board/zybo/rootfs_overlay/var/www/index.html /tmp/www/
printf '#!/bin/sh\nZYBO_SYNTH_MOCK=/tmp/regs.bin exec /tmp/zybo-synth\n' > /tmp/www/cgi-bin/synth
chmod +x /tmp/www/cgi-bin/synth
cd /tmp/www && python3 -m http.server --cgi 8000   # dann http://localhost:8000/
```

## Was hier schon getestet ist und was nicht

- Getestet: Die Simulation spielt einen A-Dur-Akkord und dekodiert den
  I2S-Strom so, wie es der Codec tut. Hüllkurve und Pegel passen, das
  Spektrum zeigt die drei Grundtöne, die Datei lässt sich als WAV anhören.
  Der Bitstream baut mit openXC7 inklusive DSP48 und IOBUF. Der Devicetree
  mit I2C0 kompiliert, `zybo-synth` kompiliert für ARM. Die Weboberfläche
  habe ich im Browser gegen den Mock-Modus durchgeklickt: Tastatur, Maus,
  Regler und Wellenformen.
- Nicht getestet und damit die spannenden Stellen auf echter Hardware:
  1. **I2C über EMIO.** Ob openXC7 die EMIO-I2C-Signale der PS7 richtig
     verdrahtet, zeigt erst `i2cdetect -y 0`. Dort sollte `1a` erscheinen.
  2. **Codec-Registerwerte.** Sie stammen aus dem Linux-Treiber `ssm2602`
     und dem Datenblatt, sind aber am Board nicht geprüft.
  3. **Pull-ups an SCL/SDA.** Ich gehe davon aus, dass das Zybo sie auf der
     Platine hat. Hängt der I2C-Bus, ist das der erste Verdacht.

### Fehlersuche

```bash
cat /sys/class/fpga_manager/fpga0/state   # muss "operating" sein
zybo-synth status                          # "samples" muss steigen
zybo-synth i2c                             # Pegel und EMIO-Signale der I2C-Leitungen
zybo-synth i2c-scan                        # Bus per Bit-Bang absuchen, 0x1a = Codec
codec-init                                 # Codec konfigurieren (EMIO, sonst Bit-Bang)
codec-init bitbang                         # direkt über Bit-Bang
```

`i2cdetect -y 0` zeigt den Codec nicht, weil der I2C-Controller des Zynq
keinen „Quick Write“ kann und die Adresse 0x1a beim Suchen überspringt.

**Ersatzweg ohne EMIO:** Das Register 0x140 kann die beiden I2C-Pins direkt
über AXI steuern. `zybo-synth i2c-write` und `codec-init` nutzen das
automatisch, wenn der PS-I2C über EMIO nicht antwortet.
