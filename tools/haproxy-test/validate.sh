#!/bin/sh
set -eu
config="${DATAPLANEAPI_TRANSACTION_FILE:-/etc/haproxy/haproxy.cfg}"
exec /usr/local/sbin/haproxy -c -f "$config"
