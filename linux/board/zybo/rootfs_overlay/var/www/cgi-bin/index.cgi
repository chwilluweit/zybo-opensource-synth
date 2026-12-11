#!/bin/sh
# BusyBox-httpd 1.38 liefert bei "/" eine 404, obwohl index.html existiert
# (am Board beobachtet, /index.html selbst geht). Für diesen Fall ruft httpd
# cgi-bin/index.cgi auf -- das liefert die Seite einfach aus.
printf 'Content-Type: text/html; charset=utf-8\r\n\r\n'
cat /var/www/index.html
