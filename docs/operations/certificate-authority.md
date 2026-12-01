# Internal certificate authority runbook

Status: draft. Public document: no real host names, domains, addresses or
secrets belong here.

## Why an internal CA

A public ACME CA can only validate names that are resolvable from its validation
network. Internal-only names cannot use a public ACME CA. Use a private ACME CA
for those names; keep the public ACME CA for publicly resolvable names.

Recommended order:

1. an existing enterprise PKI, if one is available;
2. a dedicated internal ACME CA (`step-ca`) when no enterprise PKI exists;
3. a self-signed internal CA managed by the application only as a last resort,
   because root trust distribution and rotation remain manual.

## Topology

- One dedicated internal service, reachable by the ACME clients and by the
  targets that must trust its root.
- Persistent volume for the CA configuration, provisioners, database and issued
  material.
- A DNS name and a TCP port for the ACME directory, for example
  `https://<ca-host>:<port>/acme/<provisioner>/directory`.
- Root CA private key protected offline or in a dedicated secret store; the
  online CA should use an intermediate when the chosen deployment supports it.
- Backup of the volume and of the CA password secret; test the restore before
  issuing production certificates.
- A single instance is acceptable for a small installation; add a database and
  a second instance only when availability requirements justify it.

## Installation outline

The exact commands depend on the pinned `step-ca` version. Pin an explicit
image tag or package version; never use `latest`.

1. Prepare an internal host or container with a persistent volume, a DNS name,
   a firewall rule for the ACME port and a secret for the CA password.
2. Initialize the CA with the internal DNS name, the ACME provisioner and the
   desired certificate lifetime.
3. Store the CA password and provisioner secrets in the deployment secret
   store, never in git or in a Compose file.
4. Record the root fingerprint and distribute the root to the clients and
   servers that must trust internal certificates.
5. Enable the ACME provisioner and verify the directory URL from a client.
6. Issue a test certificate for a disposable name, verify the chain and the
   hostname, then revoke or delete the test material.
7. Configure backup and a restore drill. Keep the previous root trusted during
   a planned root rotation.

A one-time installation can be performed by InfraOrgIT itself on an explicitly
approved target server. It is a privileged action: state the server, the
commands, the expected effect and the rollback before executing it. It is not
part of the automatic renewal loop.

## InfraOrgIT configuration

The application uses a configurable ACME directory URL, so the same workflow
works with a public CA, a staging CA and an internal CA.

```text
Certificates:Acme:DirectoryUrl = https://<ca-host>:<port>/acme/<provisioner>/directory
Certificates:Acme:Email = <account-email>
Certificates:Acme:ChallengeType = Dns01
Certificates:Acme:Publisher = Manual | Webhook
Certificates:Acme:WebhookUrl = <dns-automation-webhook>
Certificates:Acme:WebhookToken = <secret-reference>
Certificates:Acme:AutoValidate = false | true
```

`Manual` leaves the order pending and shows the DNS-01 TXT records in the
certificate page. An operator publishes them and clicks validate.

`Webhook` posts a small JSON document to the configured endpoint:

```json
{
  "action": "publish",
  "domain": "<domain>",
  "recordName": "_acme-challenge.<domain>",
  "value": "<txt-value>"
}
```

The endpoint must publish (and later remove) the TXT record. `AutoValidate`
must stay `false` until the webhook is verified end to end. The webhook is the
generic adapter for an internal DNS API; no provider credential is stored in
the public repository.

For a public wildcard certificate owned by another team, do not create a
per-host ACME order: import the renewed wildcard, map its SANs to the hosts and
track its expiry.

## Issuance and deployment

1. Create an ACME order for the required names (DNS-01 for wildcards and
   internal-only names).
2. Publish the TXT records manually or through the webhook.
3. Validate the order and store the issued certificate and encrypted private
   key in the inventory.
4. Deploy to HAProxy storage, a HAProxy file or an nginx file; the deployment
   service writes a backup, tests the configuration and reloads the service.
5. Verify that the target serves the expected thumbprint; keep the previous
   version for rollback.

Private keys are never written to logs or documentation. The application
stores them encrypted only when the explicit encrypted-retention exception is
enabled; otherwise the target server is the only holder after deployment.

## Trust distribution

- Servers: system trust store or the configuration of the consuming service.
- Workstations: operating-system policy or device management.
- Applications with a private trust store: explicit root configuration.
- Keep the old root trusted until every affected endpoint has the new chain.
- Document the expiry of the root and the rotation window.

## Security checklist

- CA password and provisioner secrets only in the secret store.
- Root private key offline or in the strongest available store.
- Short certificate lifetimes; renewal well before expiry.
- Audit every issuance, export, deployment and revocation.
- Restrict who can create orders and who can export private keys.
- Test restore and root rotation before production use.
- No real names, addresses or credentials in public documentation.
