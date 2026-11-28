#!/usr/bin/env bash
# fetch.sh TAG SETNAME OUTDIR SIGNER_DIGEST: downloads a reference set's release, checks that every asset carries
# a reference-set attestation signed by build.yml on main at SIGNER_DIGEST on a GitHub-hosted runner, checks
# each part's sha256 against <name>.set.json, unpacks the parts into OUTDIR, and prints LEAN_PATH=<the unpacked
# build trees>. What it took goes to stderr as `fetch: ` lines.
set -euo pipefail
shopt -s nullglob
tag=$1 name=$2 out=$3 digest=$4
[[ "$digest" =~ ^[0-9a-f]{40}$ && "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$ && "$tag" =~ ^set-[A-Za-z0-9._-]+$ ]] \
  || { echo "fetch: bad arguments" >&2; exit 2; }
mkdir -p "$out"; out=$(cd "$out" && pwd)
dl=$(mktemp -d); trap 'rm -rf "$dl"' EXIT

SECONDS=0
gh release download "$tag" --repo verificationalliance/references --dir "$dl" >&2
echo "fetch: downloaded $(ls "$dl" | wc -l) files, $(du -sb "$dl" | cut -f1) bytes, in ${SECONDS}s" >&2

SECONDS=0
for f in "$dl"/*; do
  gh attestation verify "$f" --repo verificationalliance/references \
    --predicate-type https://verificationalliance.org/attestations/reference-set/v1 \
    --signer-workflow verificationalliance/references/.github/workflows/build.yml --signer-digest "$digest" \
    --source-ref refs/heads/main --deny-self-hosted-runners > /dev/null \
    || { echo "fetch: $(basename "$f") has no valid attestation" >&2; exit 1; }
done
list=$(python3 -I - "$dl" "$name" <<'EOF'
import hashlib, json, os, re, sys
dl, name = sys.argv[1:]
with open(os.path.join(dl, name + '.set.json')) as f: s = json.load(f)
if s.get('name') != name: sys.exit(f"fetch: {name}.set.json names {s.get('name')!r}")
files = [p['file'] for p in s['parts']]
if not files or any(not re.fullmatch(re.escape(name) + r'\.tar\.zst\.part[0-9]{2}', f) for f in files) or files != sorted(set(files)):
    sys.exit('fetch: the set lists bad parts')
if sorted(os.listdir(dl)) != sorted(files + [name + '.set.json']): sys.exit('fetch: the release holds other files than the set lists')
for p in s['parts']:
    with open(os.path.join(dl, p['file']), 'rb') as f:
        if hashlib.file_digest(f, 'sha256').hexdigest() != p['sha256']: sys.exit(f"fetch: {p['file']} does not match the set")
print('\n'.join(files))
EOF
)
mapfile -t parts <<< "$list"
echo "fetch: verified in ${SECONDS}s" >&2

SECONDS=0
( cd "$dl" && cat "${parts[@]}" ) | zstd -dc | tar -xf - -C "$out" --no-same-owner
echo "fetch: unpacked $(du -sb "$out" | cut -f1) bytes in ${SECONDS}s" >&2

paths="$out/.lake/build/lib/lean"
[[ -d "$paths" ]] || { echo "fetch: the set has no root build tree" >&2; exit 1; }
for d in "$out"/.lake/packages/*/.lake/build/lib/lean; do paths="$paths:$d"; done
echo "LEAN_PATH=$paths"
