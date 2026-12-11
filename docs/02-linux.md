# Schritt 2: Minimales Linux mit Netzwerk

Ziel: Das Zybo bootet von der SD-Karte in ein kleines Linux. Du erreichst es
per SSH über die RJ45-Buchse, und Linux lädt selbst einen Bitstream in die PL.

## Was gebaut wird

| Teil | Woher | Bemerkung |
|---|---|---|
| `boot.bin` | U-Boot SPL (u-boot-xlnx) | Ersetzt den Xilinx-FSBL. Die PS-Initialisierung für das Zybo (`board/xilinx/zynq/zynq-zybo/ps7_init_gpl.c`) liegt in U-Boot unter GPL. Kein Vivado und kein Vitis nötig. |
| `u-boot.img` | U-Boot | Startet Linux über `extlinux.conf` |
| `uImage`, `system.dtb` | Xilinx-Linux 6.18 LTS | Devicetree `zynq-zybo-synth.dts` = `zynq-zybo.dts` aus dem Kernel plus Registerblock für Schritt 3 |
| `rootfs.ext4` | Buildroot 2026.11 | BusyBox, Dropbear (SSH), Avahi (`zybo.local`), fpgautil, i2c-tools |

Konfiguration: [`linux/configs/zybo_defconfig`](../linux/configs/zybo_defconfig),
Board-Dateien unter [`linux/board/zybo/`](../linux/board/zybo/).

## 1. Abhängigkeiten (Debian 13)

```bash
sudo apt install build-essential git rsync bc cpio unzip file wget \
    libncurses-dev libssl-dev python3
```

Buildroot lädt seine eigene Cross-Toolchain (Bootlin, glibc) herunter.
Du brauchst also keinen ARM-Compiler aus Debian.

## 2. Bauen

```bash
make linux
```

Der erste Durchlauf dauert je nach Rechner 30 bis 60 Minuten und braucht
etwa 10 GB Platz unter `build/`. Ergebnis:
`build/br-zybo/images/sdcard.img`.

## 3. SD-Karte schreiben

**Achtung:** Prüfe das Gerät mit `lsblk` genau. `dd` auf das falsche Gerät
überschreibt deine Festplatte.

```bash
lsblk
sudo dd if=build/br-zybo/images/sdcard.img of=/dev/sdX bs=4M conv=fsync status=progress
```

## 4. Booten

1. Jumper **JP5** auf **SD** stecken.
2. Netzwerkkabel ins Zybo, das andere Ende in deinen Router oder Switch (DHCP).
3. USB-Kabel anschließen und seriell mitlesen:
   `picocom -b 115200 /dev/ttyUSB1` (die zweite Schnittstelle des FTDI-Chips).
4. Einschalten. Nach ein paar Sekunden erscheint `zybo login:`.

Login: `root`, Passwort `zybo`.

Per SSH: `ssh root@zybo.local`. Falls mDNS bei dir nicht geht, zeigt
`ip addr` auf der seriellen Konsole die IP. Die MAC-Adresse ist fest auf
`02:5a:79:62:6f:01` gesetzt, damit dein Router immer dieselbe IP vergibt.

### Zybo direkt an einer zweiten Netzwerkkarte des PCs

Ohne Router gibt es drei Wege, von einfach nach aufwendig:

1. **Link-local, ohne jede Konfiguration.** Findet das Zybo keinen
   DHCP-Server, vergibt es sich nach etwa 30 Sekunden selbst eine Adresse
   `169.254.x.x` (avahi-autoipd). Stell die PC-Karte im NetworkManager auf
   „Nur Link-Local“ (IPv4), dann geht `ssh root@zybo.local` und
   `http://zybo.local/`.
2. **NetworkManager teilt die Verbindung.** Für die PC-Karte unter IPv4
   „Mit anderen Rechnern teilen“ wählen. Der PC macht dann DHCP auf dieser
   Karte, und das Zybo bekommt eine Adresse aus `10.42.0.x`.
3. **Feste Adresse am Zybo.** In `/etc/network/interfaces` auf dem Board
   `iface eth0 inet dhcp` ersetzen durch

   ```
   iface eth0 inet static
       address 192.168.1.2
       netmask 255.255.255.0
       hwaddress ether 02:5a:79:62:6f:01
   ```

   und `ifdown eth0; ifup eth0` ausführen. Am PC bekommt die Karte zum
   Beispiel `192.168.1.1/24`.

Schickt ein DHCP-Server keine Subnetzmaske mit, nimmt das Zybo automatisch
`/24` an. Sonst landet die Adresse als `/32` ohne Route auf `eth0`.

## 5. Bitstream aus Linux laden

Auf dem PC:

```bash
make blinky
python3 scripts/bit2bin.py fpga/blinky/blinky.bit /tmp/blinky.bin
scp /tmp/blinky.bin root@zybo.local:/lib/firmware/zybo_pl.bin
```

Auf dem Zybo:

```bash
fpga-load /lib/firmware/zybo_pl.bin
```

Die LEDs sollten jetzt dasselbe tun wie in Schritt 1. Liegt
`/lib/firmware/zybo_pl.bin` auf der Karte, lädt Linux ihn bei jedem Start
automatisch (`/etc/init.d/S30fpga`).

`bit2bin.py` entfernt den Header der `.bit`-Datei und tauscht die Bytes in
jedem 32-Bit-Wort. Dieses Format erwartet der Zynq-Treiber des
FPGA-Managers.

## Was hier schon getestet ist und was nicht

- Getestet: U-Boot SPL baut für das Zybo und enthält dessen `ps7_init`.
  Der Kernel baut mit dem Zybo-Devicetree und den Zusatzoptionen. Die
  Buildroot-Konfiguration ist gültig. `bit2bin.py` erzeugt ein `.bin` mit
  korrektem Sync-Wort.
- Nicht getestet: der komplette Buildroot-Lauf (meine Build-Umgebung kann nicht
  alle Quellen laden) und natürlich das Booten auf echter Hardware.
