#!/usr/bin/env bash
# pack.sh LIBDIR SETFILE BUILDER_COMMIT OUTDIR: the files `lean` reads when it imports a module, from LIBDIR's
# build tree and each package's (.lake/packages/<name>/.lake/build), as one zstd tar cut into parts of
# PART_BYTES (default 1.9 GB), and OUTDIR/<name>.set.json naming the set, the builder commit and each part's
# sha256.
#
# Those files are .olean, plus, for a `module`, .olean.server and .olean.private, which lean opens with it,
# and .ir.sig and .ir, which it loads when present (Lean.Environment, readModuleDataPartsOfMod and
# readIRPartsOfMod). The server's .ilean and Lake's traces and hashes stay out.
set -euo pipefail
lib=$1 setfile=$2 commit=$3 out=$4 part=${PART_BYTES:-1900000000}
fail() { echo "pack: $1" >&2; exit 2; }
[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || fail "bad builder commit"
[[ -d "$lib/.lake/build/lib/lean" ]] || fail "no build tree in $lib"
[[ ! -e "$out" || -z "$(ls -A "$out")" ]] || fail "$out is not empty"
name=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["name"])' "$setfile")
[[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,99}$ ]] || fail "bad set name"
mkdir -p "$out"
list=$(mktemp); trap 'rm -f "$list"' EXIT
( cd "$lib" && shopt -s nullglob && find .lake/build/lib/lean .lake/packages/*/.lake/build/lib/lean -type f \
    \( -name '*.olean' -o -name '*.olean.server' -o -name '*.olean.private' -o -name '*.ir.sig' -o -name '*.ir' \) \
    -print0 ) | LC_ALL=C sort -z > "$list"
[[ -s "$list" ]] || fail "nothing to pack"
tar -cf - -C "$lib" --null -T "$list" --owner=0 --group=0 --numeric-owner --mtime=@0 \
  | zstd -q -T0 -10 | split -b "$part" -d -a 2 - "$out/$name.tar.zst.part"
python3 -I - "$setfile" "$commit" "$out" "$name" <<'EOF'
import hashlib, json, os, sys
setfile, commit, out, name = sys.argv[1:]
with open(setfile) as f: s = json.load(f)
s['builder_commit'] = commit

def sha256(file):
    with open(os.path.join(out, file), 'rb') as f: return hashlib.file_digest(f, 'sha256').hexdigest()

s['parts'] = [{'file': f, 'sha256': sha256(f)} for f in sorted(os.listdir(out)) if f.startswith(name + '.tar.zst.part')]
with open(os.path.join(out, name + '.set.json'), 'w') as f: json.dump(s, f, indent=1); f.write('\n')
EOF
