CC ?= gcc
CFLAGS ?= -O2
CFLAGS += -Wall -Wextra

zybo-ctl: zybo-ctl.c
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $<

install: zybo-ctl
	install -D -m 0755 zybo-ctl $(DESTDIR)/usr/bin/zybo-ctl

clean:
	rm -f zybo-ctl
