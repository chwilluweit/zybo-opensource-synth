// zybo-synth: steuert den FPGA-Synthesizer aus fpga/synth.
//
// Kommandozeile:  zybo-synth status | note <stimme> <hz> | off <stimme> |
//                 set <name> <wert> ...
// CGI (busybox httpd, /cgi-bin/synth): Parameter im Query-String, z. B.
//   ?v=0&f=440&g=1            Stimme 0 auf 440 Hz, Taste gedrückt
//   ?wave=2&vol=150&a=20&d=200&s=60&r=400&cut=80
// Antwort ist immer der aktuelle Zustand als JSON.
//
// Register: siehe fpga/rtl/synth_regs.v (Basis 0x4000_0100).
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define REG_BASE  0x40000000u
#define REG_SIZE  0x1000u
#define ID_VALUE  0x5A59424Fu
#define FS        (100e6 / 2048.0)   /* Abtastrate des I2S-Senders */
#define ENV_MAX   16777215.0         /* 24-Bit-Hüllkurve */

enum {
    R_ID = 0x000,
    S_CTRL = 0x100, S_VOL = 0x104, S_ATT = 0x108, S_DEC = 0x10C,
    S_SUS = 0x110, S_REL = 0x114, S_CUT = 0x118, S_STATUS = 0x11C,
    S_FREQ0 = 0x120, S_GATE0 = 0x124, S_I2C = 0x140,
};

static volatile uint32_t *regs;
static uint32_t rd(unsigned o) { return regs[o / 4]; }
static void wr(unsigned o, uint32_t v) { regs[o / 4] = v; }

static int fpga_ready(void)
{
    char st[64] = "";
    FILE *f = fopen("/sys/class/fpga_manager/fpga0/state", "r");
    if (!f) return 1;
    if (!fgets(st, sizeof st, f)) st[0] = 0;
    fclose(f);
    return strncmp(st, "operating", 9) == 0;
}

/* Zum Testen ohne Board: ZYBO_SYNTH_MOCK=/tmp/regs.bin blendet statt der
 * Hardware eine Datei ein (wird bei Bedarf angelegt). */
static const char *open_mock(const char *path)
{
    int fd = open(path, O_RDWR | O_CREAT, 0644);
    if (fd < 0 || ftruncate(fd, REG_SIZE) < 0) return "Mock-Datei nicht nutzbar";
    void *p = mmap(NULL, REG_SIZE, PROT_READ | PROT_WRITE, MAP_SHARED, fd, 0);
    close(fd);
    if (p == MAP_FAILED) return "mmap fehlgeschlagen";
    regs = p;
    if (rd(R_ID) != ID_VALUE) {      /* Reset-Werte wie in synth_regs.v */
        wr(R_ID, ID_VALUE); wr(S_CTRL, 0x100); wr(S_VOL, 128); wr(S_ATT, 20000);
        wr(S_DEC, 2000); wr(S_SUS, 0xA000); wr(S_REL, 1000); wr(S_CUT, 0xFFFF);
    }
    uint32_t act = 0;                /* aktive Stimmen grob nachbilden */
    for (int v = 0; v < 4; v++) act |= (rd(S_GATE0 + 8 * v) & 1) << v;
    wr(S_STATUS, ((rd(S_STATUS) & ~0xFu) + 0x100u * 190) | act);
    return NULL;
}

static const char *open_regs(void)
{
    const char *mock = getenv("ZYBO_SYNTH_MOCK");
    if (mock) return open_mock(mock);
    if (!fpga_ready()) return "FPGA nicht konfiguriert";
    int fd = open("/dev/uio0", O_RDWR | O_SYNC);
    off_t off = 0;
    if (fd < 0) { fd = open("/dev/mem", O_RDWR | O_SYNC); off = REG_BASE; }
    if (fd < 0) return "kein Zugriff auf /dev/uio0 oder /dev/mem";
    void *p = mmap(NULL, REG_SIZE, PROT_READ | PROT_WRITE, MAP_SHARED, fd, off);
    close(fd);
    if (p == MAP_FAILED) return "mmap fehlgeschlagen";
    regs = p;
    if (rd(R_ID) != ID_VALUE) return "falscher Bitstream (ID passt nicht)";
    /* Der Synth-Bitstream liefert hier Daten, die AXI-Demo 0xDEADBEEF */
    if (rd(S_STATUS) == 0xDEADBEEFu) return "Bitstream ohne Synthesizer geladen";
    return NULL;
}

/* ---- Umrechnung zwischen Registern und Einheiten ---- */
static uint32_t ms_to_rate(double ms)
{
    if (ms <= 0) return 0;                            /* 0 = sofort */
    double r = ENV_MAX / (ms / 1000.0 * FS);
    if (r < 1) r = 1;
    if (r > ENV_MAX) r = ENV_MAX;
    return (uint32_t)r;
}
static double rate_to_ms(uint32_t r) { return r ? ENV_MAX / r / FS * 1000.0 : 0; }

/* Cutoff 0..100 % logarithmisch auf den Filterkoeffizienten */
static uint32_t pct_to_cut(double p)
{
    if (p < 0) p = 0;
    if (p > 100) p = 100;
    return (uint32_t)(65535.0 * (pow(2.0, p / 10.0) - 1.0) / 1023.0);
}
static double cut_to_pct(uint32_t c) { return 10.0 * log2(c / 65535.0 * 1023.0 + 1.0); }

static void set_param(const char *k, double v)
{
    if (!strcmp(k, "wave")) wr(S_CTRL, (rd(S_CTRL) & ~3u) | ((uint32_t)v & 3));
    else if (!strcmp(k, "vol")) wr(S_VOL, (uint32_t)v & 0xFF);
    else if (!strcmp(k, "a")) wr(S_ATT, ms_to_rate(v));
    else if (!strcmp(k, "d")) wr(S_DEC, ms_to_rate(v));
    else if (!strcmp(k, "s")) wr(S_SUS, (uint32_t)(v < 0 ? 0 : v > 100 ? 0xFFFF : v * 655.35));
    else if (!strcmp(k, "r")) wr(S_REL, ms_to_rate(v));
    else if (!strcmp(k, "cut")) wr(S_CUT, pct_to_cut(v));
    else if (!strcmp(k, "mute")) wr(S_CTRL, v ? rd(S_CTRL) & ~0x100u : rd(S_CTRL) | 0x100u);
}

static void note(int voice, double hz, int gate)
{
    if (voice < 0 || voice > 3) return;
    if (hz > 0) wr(S_FREQ0 + 8 * voice, (uint32_t)(hz * 4294967296.0 / FS));
    wr(S_GATE0 + 8 * voice, gate ? 1 : 0);
}

static void print_json(void)
{
    uint32_t st = rd(S_STATUS);
    printf("{\"wave\":%u,\"vol\":%u,\"a\":%.0f,\"d\":%.0f,\"s\":%.0f,\"r\":%.0f,"
           "\"cut\":%.0f,\"mute\":%u,\"active\":%u,\"samples\":%u}\n",
           rd(S_CTRL) & 3, rd(S_VOL), rate_to_ms(rd(S_ATT)), rate_to_ms(rd(S_DEC)),
           rd(S_SUS) / 655.35, rate_to_ms(rd(S_REL)), cut_to_pct(rd(S_CUT)),
           (rd(S_CTRL) >> 8) & 1 ? 0 : 1, st & 0xF, st >> 8);
}

static int cgi(void)
{
    const char *err = open_regs();
    printf("Content-Type: application/json\r\nCache-Control: no-store\r\n\r\n");
    if (err) { printf("{\"error\":\"%s\"}\n", err); return 0; }

    char q[512] = "";
    const char *qs = getenv("QUERY_STRING");
    if (qs) { strncpy(q, qs, sizeof q - 1); }
    int voice = -1, gate = 0; double hz = 0;
    for (char *tok = strtok(q, "&"); tok; tok = strtok(NULL, "&")) {
        char *eq = strchr(tok, '=');
        if (!eq) continue;
        *eq = 0;
        double v = atof(eq + 1);
        if (!strcmp(tok, "v")) voice = (int)v;
        else if (!strcmp(tok, "f")) hz = v;
        else if (!strcmp(tok, "g")) gate = (int)v;
        else set_param(tok, v);
    }
    if (voice >= 0) note(voice, hz, gate);
    print_json();
    return 0;
}

/* ---- I2C per Bit-Bang über das Register S_I2C (Ersatz für EMIO) ---- */
#define BB_EN   (1u << 16)
#define BB_SCL0 (1u << 17)   /* SCL auf low ziehen */
#define BB_SDA0 (1u << 18)   /* SDA auf low ziehen */
static uint32_t bb;
static void bb_set(int scl, int sda)
{
    bb = BB_EN | (scl ? 0 : BB_SCL0) | (sda ? 0 : BB_SDA0);
    wr(S_I2C, bb);
    usleep(5);
}
static int bb_sda(void) { return (rd(S_I2C) >> 1) & 1; }
static int bb_scl(void) { return rd(S_I2C) & 1; }
static void bb_start(void) { bb_set(1, 1); bb_set(1, 0); bb_set(0, 0); }
static void bb_stop(void)  { bb_set(0, 0); bb_set(1, 0); bb_set(1, 1); }
static int bb_byte(uint8_t b)     /* 1 = ACK */
{
    for (int i = 7; i >= 0; i--) {
        int bit = (b >> i) & 1;
        bb_set(0, bit); bb_set(1, bit); bb_set(0, bit);
    }
    bb_set(0, 1); bb_set(1, 1);
    int ack = !bb_sda();
    bb_set(0, 1);
    return ack;
}
static int bb_write(uint8_t addr, const uint8_t *d, int n)
{
    bb_start();
    int ok = bb_byte(addr << 1);
    for (int i = 0; ok && i < n; i++) ok = bb_byte(d[i]);
    bb_stop();
    return ok;
}
static void bb_release(void) { wr(S_I2C, 0); }

static void i2c_status(void)
{
    uint32_t v = rd(S_I2C);
    printf("Pins:     SCL=%u SDA=%u\n", v & 1, (v >> 1) & 1);
    printf("PS/EMIO:  SCL_O=%u SDA_O=%u SCL_TN=%u SDA_TN=%u (TN=1: PS treibt)\n",
           (v >> 2) & 1, (v >> 3) & 1, (v >> 4) & 1, (v >> 5) & 1);
    printf("Bit-Bang: %s\n", (v & BB_EN) ? "aktiv" : "aus (Pins gehören dem PS)");
}

static void usage(void)
{
    puts("Aufruf: zybo-synth <befehl>\n"
         "  status                  Zustand als JSON\n"
         "  note <0..3> <hz>        Stimme anschlagen\n"
         "  off <0..3>              Stimme loslassen\n"
         "  play <hz> [ms]          Ton auf Stimme 0 spielen (Standard 500 ms)\n"
         "  set <name> <wert> ...   wave 0..3, vol 0..255, a/d/r in ms,\n"
         "                          s 0..100 %, cut 0..100 %, mute 0/1\n"
         "  i2c                     Zustand der Codec-I2C-Leitungen\n"
         "  i2c-scan                Bus per Bit-Bang absuchen\n"
         "  i2c-write <addr> <byte>...  per Bit-Bang schreiben (an EMIO vorbei)");
}

int main(int argc, char **argv)
{
    if (getenv("GATEWAY_INTERFACE")) return cgi();
    if (argc < 2) { usage(); return 1; }

    const char *err = open_regs();
    if (err) { fprintf(stderr, "zybo-synth: %s\n", err); return 1; }

    if (!strcmp(argv[1], "status")) print_json();
    else if (!strcmp(argv[1], "note") && argc == 4) note(atoi(argv[2]), atof(argv[3]), 1);
    else if (!strcmp(argv[1], "off") && argc == 3) note(atoi(argv[2]), 0, 0);
    else if (!strcmp(argv[1], "play") && argc >= 3) {
        note(0, atof(argv[2]), 1);
        usleep((argc > 3 ? atoi(argv[3]) : 500) * 1000);
        note(0, 0, 0);
    } else if (!strcmp(argv[1], "set") && argc >= 4 && argc % 2 == 0) {
        for (int i = 2; i + 1 < argc; i += 2) set_param(argv[i], atof(argv[i + 1]));
    } else if (!strcmp(argv[1], "i2c")) {
        i2c_status();
    } else if (!strcmp(argv[1], "i2c-scan")) {
        bb_set(1, 1);
        printf("Leerlauf: SCL=%d SDA=%d (beide müssen 1 sein, sonst fehlen Pull-ups)\n",
               bb_scl(), bb_sda());
        for (int a = 0x08; a < 0x78; a++)
            if (bb_write(a, NULL, 0)) printf("Gerät gefunden: 0x%02x\n", a);
        bb_release();
    } else if (!strcmp(argv[1], "i2c-write") && argc >= 4) {
        uint8_t d[16]; int n = 0;
        for (int i = 3; i < argc && n < 16; i++) d[n++] = strtoul(argv[i], NULL, 0);
        int ok = bb_write(strtoul(argv[2], NULL, 0), d, n);
        bb_release();
        if (!ok) { fprintf(stderr, "zybo-synth: kein ACK\n"); return 1; }
    } else { usage(); return 1; }
    return 0;
}
