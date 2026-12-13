# app-release Specification

## Purpose
TBD - created by archiving change ci-overhaul. Update Purpose after archive.
## Requirements
### Requirement: check-tag gates the release on version and ancestry

In each of the 5 apps (Creative-Archive, Life-Manager, Notes-Archive, Rues-Arcade, Rues-Cooking-Hub), `release.yml` (on push of tag `v*`) SHALL start with job `check-tag` on `ubuntu-24.04`, which runs `scripts/release/check-tag.sh "$GITHUB_REF_NAME" "$GITHUB_SHA"`. The script SHALL fail, so that nothing is built or published, when the tag is not `v` + `package.json`'s `version`, or when the tagged commit is not an ancestor of `origin/main` (fetched in the job). It SHALL NOT look for a CI run, and the job SHALL NOT need `actions: read`. The spec lives here like `ci-security-baseline`; the apps' own release specs point at it through the sibling change `ci-overhaul` (design D2).

#### Scenario: A tag that doesn't match the version fails
- **WHEN** tag `v0.9.9` is pushed while `package.json` says `0.4.2`
- **THEN** `check-tag.sh` exits non-zero with a message naming both versions, and `build`, `smoke`, `publish` and `bump` do not run
- **proof:** unit ("Scenario: A tag that doesn't match the version fails" in each app's `scripts/release.test.ts`, git fixture)

#### Scenario: A tag on a feature branch fails
- **WHEN** the tag points at a commit that is not an ancestor of `origin/main`
- **THEN** `check-tag.sh` exits non-zero with `<tag> (<commit sha>) is not on origin/main`, and nothing is built or published
- **proof:** unit ("Scenario: A tag on a feature branch fails" in each app's `scripts/release.test.ts`, git fixture)

#### Scenario: A matching tag on main passes
- **WHEN** the tag equals `v` + the version and the commit is on `origin/main`
- **THEN** `check-tag.sh` exits 0 and `build` starts
- **proof:** unit ("Scenario: A matching tag on main passes" in each app's `scripts/release.test.ts`); manual (the S17 release run)

#### Scenario: Release looks for no CI run
- **WHEN** an app's `release.yml` is read
- **THEN** it contains no `gh run list`, no `--workflow ci.yml`, no `run-id:` and no `actions: read`
- **proof:** unit ("Scenario: Release builds its own tarball" in each app's `scripts/workflows.test.ts`)

#### Scenario: A tag re-pushed on the same commit
- **WHEN** a tag that already has a release is deleted and pushed again on the same commit
- **THEN** the run behaves as today: `gh release create --verify-tag` fails on the existing release and nothing else is published twice
- **proof:** manual (unchanged `gh release create` behaviour)

### Requirement: The release run builds its own tarball on GitHub-hosted

`release.yml` SHALL have a job `build` (`needs: check-tag`) on `ubuntu-24.04`, never on a self-hosted runner and never from the pick result, which checks out the tag, sets up Node 22 without a dependency cache, runs `npm ci` and `npm run package`, verifies `dist/*.tgz.sha256` with `sha256sum -c`, and uploads `dist/*.tgz` and `dist/*.tgz.sha256` as artifact `release-tarball` of the same run.

#### Scenario: Release builds its own tarball
- **WHEN** an app's `release.yml` is read
- **THEN** job `build` needs `check-tag`, runs on `ubuntu-24.04`, runs `npm ci`, `npm run package` and `sha256sum -c`, has no `cache:`, and uploads `release-tarball`
- **proof:** unit ("Scenario: Release builds its own tarball" in each app's `scripts/workflows.test.ts`)

#### Scenario: Release jobs run on GitHub-hosted only
- **WHEN** any job of `release.yml` is read
- **THEN** its `runs-on` is `ubuntu-24.04` (or it is the `bump` reusable call) and nothing references `needs.pick` or `homelab-check`
- **proof:** unit ("Scenario: Release jobs run on GitHub-hosted only" in each app's `scripts/workflows.test.ts`)

### Requirement: The tarball is smoke-tested before anything is published

`release.yml` SHALL have a job `smoke` (`needs: build`) on `ubuntu-24.04` that downloads `release-tarball` from the same run, verifies its sha256, unpacks it and runs `scripts/release/smoke.sh <unpacked dir>`. The script SHALL start `node build` in that directory with `PORT=3000`, `HOST=127.0.0.1` and `DATABASE_PATH` set explicitly to a file in a fresh temp directory, require `GET http://127.0.0.1:3000/healthz` to answer 200 within 60 seconds, stop the server, and on failure exit non-zero after printing the server's log to the job output.

#### Scenario: A booting tarball passes the smoke
- **WHEN** `smoke.sh` runs against an unpacked directory whose server answers `/healthz` with 200
- **THEN** it exits 0 and no server process is left running
- **proof:** unit ("Scenario: A booting tarball passes the smoke" in each app's `scripts/release.test.ts`, fixture server); manual (one local run against the real `npm run package` output on the unit's port, recorded in the unit report)

#### Scenario: A server that never comes up fails the smoke
- **WHEN** the server exits early or never answers `/healthz` with 200
- **THEN** `smoke.sh` exits non-zero within the timeout and the job output contains the server's log lines
- **proof:** unit ("Scenario: A server that never comes up fails the smoke" in each app's `scripts/release.test.ts`, fixture server)

#### Scenario: The database path is always explicit
- **WHEN** `smoke.sh` starts the server
- **THEN** `DATABASE_PATH` points into a fresh temp directory, also for Rues-Arcade, whose default database name differs, and for Life-Manager, which has no `migrations/` and no try/catch in `/healthz` (a 200 still means it booted)
- **proof:** unit ("Scenario: The database path is always explicit" in each app's `scripts/release.test.ts`)

#### Scenario: A failed smoke publishes nothing
- **WHEN** the `smoke` job fails
- **THEN** `publish` and `bump` do not run and no release, image or bump PR appears
- **proof:** unit ("Scenario: Release builds its own tarball" asserts `publish` needs `build` and `smoke`); manual (GitHub `needs` semantics)

### Requirement: publish ships the tarball from the same run

`publish` (`needs: [build, smoke]`, `ubuntu-24.04`) SHALL download `release-tarball` from the same run (no `run-id`, no `github-token`), verify its sha256, attest build provenance, and create the GitHub Release with the tarball and checksum as today. Life-Manager and Rues-Arcade SHALL build and push their GHCR image from the verified tarball as today. The `bump` job SHALL call `bump-pin.yml` after `publish` unchanged, opening the bump PR in Homelab-Managment.

#### Scenario: publish uses the run's own artifact
- **WHEN** an app's `release.yml` is read
- **THEN** `publish` needs `build` and `smoke`, its download step names `release-tarball` without `run-id`, and it runs `sha256sum -c`, `attest-build-provenance` and `gh release create … --verify-tag`
- **proof:** unit ("Scenario: Release builds its own tarball" in each app's `scripts/workflows.test.ts`)

#### Scenario: The image is built from the verified tarball
- **WHEN** Life-Manager's or Rues-Arcade's `publish` runs
- **THEN** the GHCR image is built from the unpacked verified tarball and attested, as before
- **proof:** unit ("Scenario: Release builds its own tarball" asserts the image steps stay after the checksum step in Life-Manager and Rues-Arcade); manual (the S17 release run)

### Requirement: Each app ships a version bump whose release proves the new path

Each app SHALL bump its version in `package.json` and `package-lock.json` in the change (patch, confirmed by Rue at Gate 1: Creative-Archive 0.3.0 → 0.3.1, Life-Manager 0.11.1 → 0.11.2, Notes-Archive 0.4.1 → 0.4.2, Rues-Arcade 0.7.5 → 0.7.6, Rues-Cooking-Hub 0.4.1 → 0.4.2). After the app's PR is merged, the tag `v<new version>` on the merge commit SHALL run green through `check-tag` → `build` → `smoke` → `publish` → `bump` and open a Homelab-Managment bump PR.

#### Scenario: Package and lockfile carry the new version
- **WHEN** `package.json` and the root entry of `package-lock.json` are read on the app's branch
- **THEN** both carry the new version
- **proof:** unit (the app's retitled version test, e.g. Life-Manager "Scenario: Package and lockfile carry 0.11.2")

#### Scenario: The tag's release runs the new path
- **WHEN** Rue's approved tag `v<new version>` is pushed on the merge commit
- **THEN** the release run shows `check-tag`, `build`, `smoke`, `publish` and `bump` green, the release carries the tarball and checksum, and a `chore(<app>): bump to v<new version>` PR opens in Homelab-Managment
- **proof:** manual (live release after merge, one per app)

