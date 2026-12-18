#!/bin/sh
set -eu

mkdir -p /etc/haproxy/certs /etc/haproxy/maps /etc/haproxy/ssl \
    /etc/haproxy/general /etc/haproxy/spoe /etc/dataplaneapi \
    /run/haproxy /var/lib/dataplaneapi/transactions \
    /var/lib/dataplaneapi/backups

# The certificate lives in the directory the Data Plane API manages, so the
# storage endpoints can replace the file the fixture actually serves.
if [ ! -f /etc/haproxy/ssl/onestep.pem ]; then
    openssl req -x509 -newkey rsa:2048 -nodes -days 2 \
        -subj "/CN=onestep.example" \
        -keyout /tmp/onestep.key -out /tmp/onestep.crt >/dev/null 2>&1
    cat /tmp/onestep.key /tmp/onestep.crt > /etc/haproxy/ssl/onestep.pem
    chmod 600 /etc/haproxy/ssl/onestep.pem
    rm -f /tmp/onestep.key /tmp/onestep.crt
fi

# The API client requires https for Direct transport: expose a self-signed TLS
# listener so an instance can point at the fixture without weakening the API.
if [ ! -f /etc/dataplaneapi/tls.crt ] || [ ! -f /etc/dataplaneapi/tls.key ]; then
    openssl req -x509 -newkey rsa:2048 -nodes -days 2 \
        -subj "/CN=localhost" \
        -addext "subjectAltName=IP:127.0.0.1,DNS:localhost" \
        -keyout /etc/dataplaneapi/tls.key \
        -out /etc/dataplaneapi/tls.crt >/dev/null 2>&1
    chmod 600 /etc/dataplaneapi/tls.key
fi

cp /etc/haproxy-test/haproxy.cfg /etc/haproxy/haproxy.cfg
cp /etc/haproxy-test/dataplaneapi.yml /etc/dataplaneapi/dataplaneapi.yml

/usr/local/sbin/haproxy -W -db -p /var/run/haproxy.pid \
    -f /etc/haproxy/haproxy.cfg &
HAPROXY_PID=$!

for _ in $(seq 1 30); do
    [ -S /run/haproxy/admin.sock ] && break
    sleep 1
done

/usr/local/bin/dataplaneapi -f /etc/dataplaneapi/dataplaneapi.yml &
DPAPI_PID=$!

stop() {
    kill -TERM "$DPAPI_PID" 2>/dev/null || true
    kill -TERM "$(cat /var/run/haproxy.pid 2>/dev/null || echo "$HAPROXY_PID")" 2>/dev/null || true
}
trap stop TERM INT

wait "$DPAPI_PID"
