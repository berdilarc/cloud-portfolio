#!/bin/bash
mkdir -p /var/www
hostname > /var/www/index.html
systemd-run --unit web python3 -m http.server 80 --directory /var/www
