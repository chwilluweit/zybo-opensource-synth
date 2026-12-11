// zybo-ctl: steuert die FPGA-Cores aus fpga/axi_demo über AXI.
//
// Der Registerblock liegt bei 0x4000_0000 und wird über /dev/uio0
// eingeblendet (Fallback: /dev/mem). Siehe fpga/rtl/zybo_regs.v.
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

#define REG_BASE   0x40000000u
#define REG_SIZE   0x1000u

enum {
    R_ID = 0x00, R_CTRL = 0x04, R_LED = 0x08, R_BRIGHT = 0x0C,
    R_DIV = 0x10, R_TICKS = 0x14, R_INPUT = 0x18, R_SCRATCH = 0x1C,
};
#define ID_VALUE 0x5A59424Fu
#define CLK_HZ   100000000u

static volatile uint32_t *regs;

static uint32_t rd(unsigned off) { return regs[off / 4]; }
static void wr(unsigned off, uint32_t v) { regs[off / 4] = v; }

static int fpga_ready(void)
{
    char state[64] = "";
    FILE *f = fopen("/sys/class/fpga_manager/fpga0/state", "r");
    if (!f) return 1; /* kein FPGA-Manager: nicht prüfbar, weitermachen */
    if (!fgets(state, sizeof state, f)) state[0] = 0;
    fclose(f);
    return strncmp(state, "operating", 9) == 0;
}

static int map_regs(void)
{
    int fd = open("/dev/uio0", O_RDWR | O_SYNC);
    off_t off = 0;
    if (fd < 0) {
        fd = open("/dev/mem", O_RDWR | O_SYNC);
        off = REG_BASE;
    }
    if (fd < 0) {
        fprintf(stderr, "Weder /dev/uio0 noch /dev/mem: %s\n", strerror(errno));
        return -1;
    }
    void *p = mmap(NULL, REG_SIZE, PROT_READ | PROT_WRITE, MAP_SHARED, fd, off);
    close(fd);
    if (p == MAP_FAILED) {
        fprintf(stderr, "mmap: %s\n", strerror(errno));
        return -1;
    }
    regs = p;
    return 0;
}

static void usage(void)
{
    puts("Aufruf: zybo-ctl <befehl> [werte]\n"
         "  info                 alle Register anzeigen\n"
         "  led <0..15>          LEDs von Hand setzen (schaltet Muster aus)\n"
         "  pattern <0..3>       Mustergenerator an: 0 Zähler, 1 Lauflicht,\n"
         "                       2 Pingpong, 3 Blinken\n"
         "  speed <hz>           Ticks pro Sekunde für den Mustergenerator\n"
         "  bright <0..255> [b1 b2 b3]  Helligkeit (eine für alle oder vier)\n"
         "  watch                Schalter und Taster live anzeigen (Strg+C)\n"
         "  peek <off>           Register lesen\n"
         "  poke <off> <wert>    Register schreiben");
}

static unsigned long num(const char *s) { return strtoul(s, NULL, 0); }

int main(int argc, char **argv)
{
    if (argc < 2) { usage(); return 1; }
    if (!fpga_ready()) {
        fprintf(stderr, "FPGA nicht konfiguriert. Erst den Bitstream laden:\n"
                        "  fpga-load /lib/firmware/zybo_pl.bin\n");
        return 1;
    }
    if (map_regs()) return 1;
    if (rd(R_ID) != ID_VALUE) {
        fprintf(stderr, "Unerwartete ID 0x%08x, falscher Bitstream?\n", rd(R_ID));
        return 1;
    }

    const char *cmd = argv[1];
    if (!strcmp(cmd, "info")) {
        uint32_t c = rd(R_CTRL), in = rd(R_INPUT), div = rd(R_DIV);
        static const char *names[] = { "Zähler", "Lauflicht", "Pingpong", "Blinken" };
        printf("ID       0x%08x\n", rd(R_ID));
        printf("CTRL     0x%08x  (%s, Muster %s)\n", c,
               (c & 1) ? "Mustergenerator" : "Handbetrieb", names[(c >> 1) & 3]);
        printf("LED      0x%x\n", rd(R_LED) & 0xF);
        printf("BRIGHT   0x%08x\n", rd(R_BRIGHT));
        printf("DIV      %u  (%.2f Ticks/s)\n", div, div ? (double)CLK_HZ / div : 0.0);
        printf("TICKS    %u\n", rd(R_TICKS));
        printf("Schalter %u%u%u%u  Taster %u%u%u%u\n",
               (in >> 3) & 1, (in >> 2) & 1, (in >> 1) & 1, in & 1,
               (in >> 7) & 1, (in >> 6) & 1, (in >> 5) & 1, (in >> 4) & 1);
    } else if (!strcmp(cmd, "led") && argc == 3) {
        wr(R_CTRL, rd(R_CTRL) & ~1u);
        wr(R_LED, num(argv[2]) & 0xF);
    } else if (!strcmp(cmd, "pattern") && argc == 3) {
        wr(R_CTRL, 1u | ((num(argv[2]) & 3) << 1));
    } else if (!strcmp(cmd, "speed") && argc == 3) {
        double hz = atof(argv[2]);
        if (hz <= 0) { fprintf(stderr, "speed muss > 0 sein\n"); return 1; }
        wr(R_DIV, (uint32_t)(CLK_HZ / hz));
    } else if (!strcmp(cmd, "bright") && (argc == 3 || argc == 6)) {
        uint32_t v = 0;
        for (int i = 0; i < 4; i++)
            v |= (num(argv[argc == 3 ? 2 : 2 + i]) & 0xFF) << (8 * i);
        wr(R_BRIGHT, v);
    } else if (!strcmp(cmd, "watch")) {
        uint32_t last = ~0u;
        for (;;) {
            uint32_t in = rd(R_INPUT);
            if (in != last) {
                printf("Schalter %u%u%u%u  Taster %u%u%u%u\n",
                       (in >> 3) & 1, (in >> 2) & 1, (in >> 1) & 1, in & 1,
                       (in >> 7) & 1, (in >> 6) & 1, (in >> 5) & 1, (in >> 4) & 1);
                fflush(stdout);
                last = in;
            }
            usleep(20000);
        }
    } else if (!strcmp(cmd, "peek") && argc == 3) {
        printf("0x%08x\n", rd(num(argv[2]) & 0xFFC));
    } else if (!strcmp(cmd, "poke") && argc == 4) {
        wr(num(argv[2]) & 0xFFC, num(argv[3]));
    } else {
        usage();
        return 1;
    }
    return 0;
}
