# Release

Local procedure to tag a `v0.MINOR.PATCH` version. No automatic push.

## Preconditions

- Clean working tree and `main` branch in the five repos (`InfraOrgITApi`,
  `InfraOrgITWeb`, `InfraOrgITDocker`, `InfraOrgITDesktop`, `AllInfraOrgIT`),
  with `dev` already merged into `main` and the branch pushed. The desktop tag
  is created only from `main`.
- Green gates: `make ci` (build `-warnaserror`, unit/integration, Biome, tsc,
  Vitest, frontend build, `jq versions.lock`, generated OpenAPI without drift)
  and `make desktop-ci` (`npm ci` plus `npm run test:unit` in
  `InfraOrgITDesktop/electron`).
- Stack running for `make e2e` (or `E2E_BASE_URL`); `SKIP_E2E=1` only for local tests.
- OpenAPI regenerated and committed (`make openapi`, no diff).
- Version tags only from `main`: merging with `[Major]`, `[Minor]` or `[Patch]`
  in the title creates the tag automatically on API/Web; `make release` skips
  existing tags and completes the others. `v*` is protected from update and
  deletion, and the docker workflow checks that the tagged commit is on `main`.
  The desktop `publish` workflow does not create tags and checks that the
  tagged commit is on `main` before it builds the Electron packages.
- Pre-deploy backup executed (`make backup`) and restore tested.
- Phase 7: the rehearsal on a real legacy dump remains a known blocker; the synthetic release does not cover the real cutover.

## Command

```bash
cd AllInfraOrgIT
make release VERSION=0.8.0
```

`scripts/release.sh`:

1. rejects versions not `0.x.y`, branch other than `main`, dirty working tree and already existing tags;
2. runs `make ci`, `make desktop-ci` (npm unit tests) and `make e2e`
   (`SKIP_GATES=1`/`SKIP_E2E=1` only for testing);
3. writes `versions.lock` with `generatedAt` and the current SHAs of the four application repos (`InfraOrgITApi`, `InfraOrgITWeb`, `InfraOrgITDocker`, `InfraOrgITDesktop`);
4. when the `v0.8.0` API/Web images are already published by the `tag` workflow (the `[Minor]`/`[Patch]` flow), records their GHCR digests under `images`; otherwise prints the missing digests and leaves `images` out;
5. commits `:bookmark: release v0.8.0` in the meta repo;
6. creates the annotated tag `v0.8.0` in the four repos and in the meta repo;
7. prints the push commands, to be run by hand.

`versions.lock` is generated: do not edit it by hand. `repos` is an object of
commit SHAs keyed by repo name, so the desktop entry is additive. The committed
file keeps its three entries until the next `make release`, which adds
`InfraOrgITDesktop`. `images` is optional and holds the full immutable
references (`api`, `web`), e.g.
`ghcr.io/senseikiritof/infraorgit-api@sha256:...`. Consumers only validate the
JSON (`jq empty`) and read the keys they need; they must ignore unknown keys.

### Image digests after the push

With the local-tag flow the `vX.Y.Z` tag is pushed after `make release`, so the
images do not exist yet when the lock is written. Once the API/Web `docker`
workflows finish on that tag, complete the lock from `main`:

```bash
make lock-images VERSION=0.19.0
# api=ghcr.io/senseikiritof/infraorgit-api@sha256:...
# web=ghcr.io/senseikiritof/infraorgit-web@sha256:...
git add versions.lock
git commit -m ":lock: image digests v0.19.0"
```

`scripts/lock-images.sh` resolves the multi-arch manifest digest with
`docker buildx imagetools inspect` and fails if either tag is not published.
For a deploy pinned to those digests set `API_TAG=0.19.0`,
`API_DIGEST=<sha256 from api>`, `WEB_TAG=0.19.0` and `WEB_DIGEST=<sha256 from
web>` in `deploy/.env` (`check-env.sh` accepts `X.Y.Z` plus digest; Compose
renders `<repository>:<tag>@sha256:...`).

### Resolving a commit from a published `versions.lock`

A `versions.lock` committed on an older tag may name a Desktop commit that is no
longer the tip of `main` or `dev`. Resolve it by SHA instead of by branch:

```bash
git -C InfraOrgITDesktop fetch origin <sha>
git -C InfraOrgITDesktop checkout <sha>
```

GitHub serves any commit referenced by a pull request ref, so the fetch works
even when no branch or tag points at it. Skip the checkout and use
`git -C InfraOrgITDesktop show <sha>:electron/package.json` when only a file is
needed. The desktop SHA pins the source; it is not deployed on the server, so a
server rollout only needs the API, Web and Docker entries.

## Fast release after green PRs

When every `dev -> main` pull request is green on the exact commits being
released, the same gates already ran in CI. Skip the local rerun:

```bash
SKIP_GATES=1 make release VERSION=0.x.y
```

`make e2e` still runs; add `SKIP_E2E=1` only when the browser suite is not
needed. Use the full run when CI is red, when a repository changed after the
green PR, or for the first release of a branch. Record "CI green on <SHAs>" in
the release notes.

## Push and deploy

Local tags are not a public release. After verification:

```bash
git -C InfraOrgITApi push origin main --follow-tags
git -C InfraOrgITWeb push origin main --follow-tags
git -C InfraOrgITDocker push origin main --follow-tags
git -C InfraOrgITDesktop push origin main --follow-tags
git -C AllInfraOrgIT push origin main --follow-tags
```

Pushing the tag starts the API/Web image builds and the desktop Electron
publish workflow. Wait for both before announcing the version.

The server deploy starts from `versions.lock`: checkout of the API/Web/Docker
SHAs, image build with `API_TAG=0.8.0`, `make full`, `migrate` job, smoke test
(login, inventory, diagram, health/ready). The desktop SHA pins the source but
is not deployed on the server.

## Published images

`.github/workflows/docker.yml` publishes branch images (`main`, `dev`,
`sha-<commit>`) on every push, so `deploy/compose.yaml` can run without a
release. The `v*` tags publish the versioned images to GHCR:

- `ghcr.io/senseikiritof/infraorgit-api:0.8.0` (`0.8`, `sha-<commit>`, `latest`)
- `ghcr.io/senseikiritof/infraorgit-web:0.8.0` (same tags)

Before deploying, check `gh run list --workflow docker.yml` in both repos and the image pull. On a host without a local build, use `API_TAG=0.8.0` and `WEB_TAG=0.8.0` with the Compose `image:` instead of `build:`.

## Desktop release

The desktop repo is tagged with the same `v0.MINOR.PATCH`, from `main`. The
`v*` tag push triggers `.github/workflows/publish.yml`, which:

- builds the Electron packages for macOS arm64 (`osx-arm64`), macOS Intel
  (`osx-x64`), Windows x64 (`win-x64`) and Linux x64 (`linux-x64`);
- uploads the archives and their `.sha256` files as workflow artifacts and to
  the GitHub Release named after the tag (created or updated, never a new tag);
- builds `checksums.txt` with all archive hashes, signs it with the
  `UPDATE_SIGNING_KEY` repository secret and verifies the result against
  `electron/update-public.pem`; the release fails when the secret is missing,
  so an unsigned release is never published;
- publishes unsigned packages. macOS signing/notarization and Windows signing
  are not configured; a future signing setup can add them without changing the
  tag flow.

The Electron app is built with npm and packaged by the workflow. Never commit
certificates or passwords. The manifest signing key lives only in the
`UPDATE_SIGNING_KEY` secret: rotate it together with `electron/update-public.pem`.

Manual `workflow_dispatch` runs only upload workflow artifacts. Re-running the
workflow for the same tag updates the existing GitHub Release.

## Rollback

- Restore the pre-deploy backup (`CONFIRM_RESTORE=yes make restore BACKUP_DIR=...`).
- Checkout of the previous tag's `versions.lock` and new deploy.
- Keycloak: SSO sessions may expire; users remain.
- Desktop: publish a new tag rather than re-tagging an existing one.

## Status 2026-11-13

`make release` integrated with `InfraOrgITDesktop`: desktop gate
(`make desktop-ci`, npm unit tests), SHAs in `versions.lock`, tag and push
instructions, and the Electron GitHub Release are part of the runbook. Guards
verified (invalid version → exit 2, dirty working tree → exit 1). Release not
executed: the real Phase 7 is still open.
