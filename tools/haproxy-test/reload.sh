#!/bin/sh
set -eu
kill -USR2 "$(cat /var/run/haproxy.pid)"
