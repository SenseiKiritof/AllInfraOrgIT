#!/bin/sh
set -eu
/usr/local/sbin/haproxy -c -f /etc/haproxy/haproxy.cfg
