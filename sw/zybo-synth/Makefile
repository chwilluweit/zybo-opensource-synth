CC ?= gcc
CFLAGS ?= -O2
CFLAGS += -Wall -Wextra
LDLIBS += -lm

zybo-synth: zybo-synth.c
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ $< $(LDLIBS)

install: zybo-synth
	install -D -m 0755 zybo-synth $(DESTDIR)/usr/bin/zybo-synth
	install -d $(DESTDIR)/var/www/cgi-bin
	ln -sf /usr/bin/zybo-synth $(DESTDIR)/var/www/cgi-bin/synth

clean:
	rm -f zybo-synth
