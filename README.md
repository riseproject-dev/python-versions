# python-versions (riscv64)

[RISE](https://riseproject.dev) is a collaborative, industry-led initiative under the Linux Foundation
that accelerates open-source software development for the RISC-V architecture.

Prebuilt CPython binaries for `linux/riscv64`, published as GitHub Releases, following
the same layout as [`actions/python-versions`](https://github.com/actions/python-versions)
so downstream tooling (`actions/setup-python`, toolcache scripts) can consume
them unchanged. Free-threaded (`--disable-gil`) variants are published as
additional assets on the same release for CPython 3.13+.

A scheduled workflow polls [`python/cpython`](https://github.com/python/cpython)
for new version tags (stable plus `a`/`b`/`rc` prereleases from 3.10 onward) and
dispatches a build for every tag whose latest release here is missing a
platform:

| Platform       | Python | Built on                                                              | Compiler |
| -------------- | ------ | --------------------------------------------------------------------- | -------- |
| `linux-24.04`  | 3.10+  | natively, GitHub-hosted `ubuntu-24.04-riscv` runner (`ubuntu:24.04`)  | gcc-14   |
| `linux-26.04`  | 3.11+  | `ubuntu:26.04` riscv64 container under QEMU on `ubuntu-latest`        | gcc-15   |

All platforms for a version are published together in a single release, like
upstream. `actions/setup-python` picks the file whose `platform_version`
matches the runner's Ubuntu version.

## Usage with `actions/setup-python`

Since [v7.1.0](https://github.com/actions/setup-python/releases/tag/v7.1.0),
`actions/setup-python` accepts a `mirror` input. Point it at this repository to
install these RISC-V builds on any `linux/riscv64` runner:

```yaml
steps:
- uses: actions/checkout@v7
- uses: actions/setup-python@v7
  with:
    python-version: '3.12'
    mirror: https://raw.githubusercontent.com/riseproject-dev/python-versions/refs/heads/main/
- run: python my_script.py
```

On `ubuntu-24.04-riscv` runners, common versions (3.11–3.15, plus `3.14t` and
`3.15t`) are already installed, so `mirror` is only needed for other versions.

## Release / asset naming

Release **tags** include the GitHub Actions `run_id` of the build so rebuilds
don't clobber older artefacts. Release **titles** and **notes** stay at the
plain normalised version.

| CPython tag  | Release title    | Release tag                      | Asset                                                                 |
| ------------ | ---------------- | -------------------------------- | --------------------------------------------------------------------- |
| `v3.10.20`   | `3.10.20`        | `3.10.20-<run_id>`               | `python-3.10.20-linux-24.04-riscv64.tar.gz`                           |
| `v3.12.13`   | `3.12.13`        | `3.12.13-<run_id>`               | `python-3.12.13-linux-{24.04,26.04}-riscv64.tar.gz`                   |
| `v3.13.3`    | `3.13.3`         | `3.13.3-<run_id>`                | `python-3.13.3-linux-{24.04,26.04}-riscv64.tar.gz` (+ `-freethreaded`) |
| `v3.15.0a7`  | `3.15.0-alpha.7` | `3.15.0-alpha.7-<run_id>`        | `python-3.15.0-alpha.7-linux-{24.04,26.04}-riscv64.tar.gz` (+ `-freethreaded`) |

## Using a release

```sh
tar -xzf python-3.12.13-linux-24.04-riscv64.tar.gz
./python-3.12.13-linux-24.04-riscv64/bin/python3.12 --version
```

Or, to install into the GitHub Actions toolcache layout (`setup-python` compatible):

```sh
cd python-3.12.13-linux-24.04-riscv64
./setup.sh
```

## Versions manifest

`versions-manifest.json` at the repo root lists every published release in the
same schema as
[`actions/python-versions`](https://github.com/actions/python-versions/blob/main/versions-manifest.json),
mapping each `version` to its `release_url` and per-file `download_url`s.

The `Update versions-manifest.json` workflow regenerates it from the
authoritative release list whenever a release is published or deleted (and on
manual dispatch). Changes are force-pushed to the `auto/update-manifest` branch
as a single rolling PR against `main`.

## Manual dispatch

- Build one tag: trigger the **Build Python** workflow with `cpython_tag=v3.12.13`. It builds every platform (and free-threaded for 3.13+) and publishes them as one release.
- Backfill: trigger **Check CPython releases** (use `dry-run=true` to list candidates, `max-parallelism` to bound concurrent builds). Any tag whose latest release lacks a required platform is rebuilt.
