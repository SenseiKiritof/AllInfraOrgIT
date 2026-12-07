FROM haproxytech/haproxy-ubuntu:3.2.25

ARG DPA_VERSION=3.2.20
USER root

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl openssl \
    && curl -fsSL -o /tmp/dataplaneapi.deb \
       "https://github.com/haproxytech/dataplaneapi/releases/download/v${DPA_VERSION}/dataplaneapi_${DPA_VERSION}_linux_amd64.deb" \
    && dpkg-deb -x /tmp/dataplaneapi.deb /tmp/dataplaneapi \
    && cp "$(find /tmp/dataplaneapi -type f -name dataplaneapi | head -1)" /usr/local/bin/dataplaneapi \
    && chmod 755 /usr/local/bin/dataplaneapi \
    && rm -rf /var/lib/apt/lists/* /tmp/dataplaneapi /tmp/dataplaneapi.deb

COPY config/ /etc/haproxy-test/
COPY entrypoint.sh /usr/local/bin/haproxy-test-entrypoint
COPY reload.sh /usr/local/bin/haproxy-test-reload
COPY validate.sh /usr/local/bin/haproxy-test-validate
RUN chmod 755 /usr/local/bin/haproxy-test-entrypoint \
    /usr/local/bin/haproxy-test-reload \
    /usr/local/bin/haproxy-test-validate

EXPOSE 8443 8404 5555

ENTRYPOINT ["/usr/local/bin/haproxy-test-entrypoint"]
