# HAProxy 3.2 test stack

Disposable local HAProxy 3.2.25 with the Data Plane API 3.2.20, used only for
development and integration tests. It never points at the Fastweb VMs.

The fixture is derived from the `ws201OneStep` configuration with real hosts,
IPs, hashes and passwords replaced by test values. It keeps the directives
InfraOrgIT does not model (`expose-experimental-directives`, `set-src`,
`normalize-uri`, `http-check`, `http-after-response`) so tests can assert that
structured edits do not lose them.

## Start

```sh
make haproxy-test-up
```

Endpoints:

| Service | URL | Credentials |
|---|---|---|
| Data Plane API | http://localhost:15555/v3 | `admin` / `local-test` |
| Data Plane API (TLS, self-signed) | https://localhost:15556/v3 | `admin` / `local-test` |
| HAProxy HTTPS | https://localhost:18443 | self-signed |
| HAProxy stats | https://localhost:18404 | `admin` / `test` |

The DPA uses a custom reload command (`kill -USR2` to the HAProxy master).
The configuration version starts at 1 and increases on every commit.

## Verify

```sh
make haproxy-test-verify
```

This checks that the transaction path is `/services/haproxy/transactions`,
that the old `/configuration/transactions` path returns 404, that a transaction
can be committed with a reload, and that the unmodeled fixture directives are
still in the raw configuration.

## Stop

```sh
make haproxy-test-down
```

The stack has no volumes: stopping and starting it restores the fixture.
