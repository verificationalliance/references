# references

Lean libraries built from source, as signed references for the
[Verification Alliance](https://verificationalliance.org) proof check.

A reference set (`sets/<name>.json`) pins a Lean toolchain by sha256 and a library with every package it
pins, each at a commit of its official repository. `build.yml` builds the set from source on a GitHub-hosted
runner in this organisation: it never downloads a prebuilt `.olean` (no `lake exe cache get`), and it stops
if the library's own manifest differs from the set. The built `.olean` files are then published as a release
with a GitHub attestation, which the proof check verifies before it compares a project's use of a library
name with the library's own definition.

Run a build: `gh workflow run build.yml -R verificationalliance/references -f set=mathlib-v4.36.0`.

Tests: `python3 -I -m unittest discover -s tests`.
