# ADR-015 — HAProxy management: RBAC, clusters, bindings, certificates, transport

- Status: accepted
- Date: 2026-12-10
- Decision: P12 of the HAProxy completion plan

## Context

InfraOrgIT is absorbing the capabilities of the standalone HAProxy Manager:
discovery, live metrics, runtime actions, configuration read/write and the
inventory binding. The inventory already models proxy hops as
`ProxyConnection` + `ProxyRoute`, with `ServerApplication` deployments and a
per-environment RBAC (`SystemAdmin` is not an environment role, D7=B).

Three forces collide:

1. HAProxy live configuration is a read model that changes on its own; the
   inventory is curated by humans. Rewriting inventory rows on every HAProxy
   reload would corrupt both.
2. A cluster has several nodes, each with its own `Configuration-Version`.
   There is no distributed transaction across nodes.
3. Several decisions were already taken during implementation and must be
   recorded once, in a verifiable way, instead of being re-litigated per
   package.

## Decision

**Transport.** `HaproxyInstance.Transport` accepts `Direct` and `SshForward`.
`DesktopRelay` is **deferred, not implemented**: it stays as a schema value but
is out of validation, out of the instance select and out of the frontend types,
until a real case exists where a node is reachable only from a workstation. A
legacy database value is shown as unsupported and never breaks the runners.
Consequence: in server mode the API manages a node only when it can SSH to it;
when it cannot, local mode is the only path.

**RBAC.** Reads require `ServerOperator` on the environment of the instance
server; `ServerAdmin` is required for raw configuration and every write
(config, certificates, plans, cluster definitions, binding decisions). Data
Plane API passwords follow the SSH credential rule: `SystemAdmin` only.
`SystemAdmin` does not imply `ServerAdmin`.

**Clusters.** A cluster is an explicit `HaproxyCluster` row; instances join it
through `HaproxyInstance.ClusterId`. An apply on a cluster creates one parent
`HaproxyChangePlan` plus one child per node, each with its own base version,
diff and outcome. Only the parent is applicable. The sequence is: read-only
pre-flight on every node (reachability, expected version, validation), a lock
per cluster, the canary first with a bounded health check, then the remaining
nodes sequentially. On failure only the nodes already written are rolled
back; if a rollback fails the parent becomes `RollbackFailed` and the cluster
is divergent until a successful apply on every node. Only one apply per cluster
runs at a time; the lock lives in memory, which assumes a single API replica.

**Canary.** The canary is chosen at apply time. The default is the only node
whose linked `ServerApplication.HaRole` is `Primary`; when there is no unique
Primary the user must choose.

**Bindings.** `HaproxyRouteBinding` links a route snapshot to a `ProxyRoute` of
the same environment by virtual host and listen port. A unique match is
confirmed automatically, an ambiguous one stays `Suggested` until an admin
decides, and an `Ignored` pairing is never proposed again. The live read model
never writes inventory rows: creating `ProxyRoute` / `ProxyConnection` /
deployment requires an explicit action with preview.

**Project mapping.** Derived from `ApplicationEnvironment.Hostname` plus
`Project.Applications`. A host with no match is flagged "progetto non
associato" and the user assigns it, creates the missing environment or ignores
it. No `ProjectHost` is introduced in this release.

**Diagrams.** HAProxy edges are derived in the web client from `Confirmed`
bindings only, from the instance server (or its deployment) to the target the
linked `ProxyConnection` already draws. They are never persisted, exactly like
the virtual-host and dependency edges, and they have their own style and
legend entry. `DiagramEdge` and `DiagramNodeType` are untouched.

**Certificates.** HAProxy certificates are read as metadata (domains, issuer,
validity, size), never the private key. Adoption into the inventory catalogue
is an explicit per-certificate action, `ServerAdmin` only, recorded in the
audit: the catalogue record carries the public certificate with
`HasPrivateKey=false` and no deploy or rollback from the catalogue. A
thumbprint already present links the existing record instead of duplicating
it.

**Audit.** Every write records an `AuditEvents` entry: cluster apply and
rollback failures, plan apply, certificate upload/replace/delete/adoption,
binding decision and bulk confirm. No raw configuration, secret or encrypted
input ever reaches the audit detail.

**Import.** Instances and projects only, passwords re-entered by hand, no
history and no metrics: the append-only hash chain cannot absorb foreign rows.

## Alternatives considered

- **Rewrite inventory from the live configuration.** Rejected: a reload would
  silently change deployment targets and diagrams, and the inventory would
  lose its curated meaning.
- **One transaction across cluster nodes.** Rejected: the Data Plane API
  transaction is per node; pretending otherwise would report a false atomicity.
- **A separate table per cluster plan.** Rejected: `HaproxyChangePlan` already
  carries status, TTL and audit; a nullable `ClusterId` and `ParentPlanId` model
  the parent/child relation without a second lifecycle.
- **Persisting HAProxy diagram edges.** Rejected: they are derived from
  bindings, so a persisted copy would go stale the moment a binding changes.
- **`ProjectHost` table.** Rejected for this release: `ApplicationEnvironment`
  already holds the host and the project relation exists through the
  application.
- **Splitting certificates into a shared service.** Deferred: the HAProxy
  certificate endpoint delegates to the canonical service but a second CRUD
  path remains, and unifying it needs a dedicated refactor of `ImportAsync`.

## Consequences

- The inventory stays curated and the live read model stays disposable; the
  binding table is the only bridge, and it is explicit.
- Cluster apply is honest about partial failure: divergence is a first-class
  state with an audit trail, not a silent drift.
- The in-memory cluster lock is a known ceiling: with more than one API replica
  it must move to the database or a distributed lock. Documented in code with a
  `shortcut:` comment.
- A proxy the API cannot reach over SSH is not manageable from server mode:
  until `DesktopRelay` ships, local mode is the workaround, with no central
  collector while the app is closed.
- Diagram edges require the web client to build them; an API consumer does not
  get them persisted, which is intentional.
- Unmatched hosts accumulate as `Suggested` bindings until someone decides;
  they are visible in the server detail and can be confirmed in bulk.
- The second certificate CRUD path (`HaproxyEndpoints` versus the canonical
  `CertificateEndpoints.ImportAsync`) remains technical debt with a named
  refactor.
