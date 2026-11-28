#!/usr/bin/env bash
# Packs a tiny fake Lake tree and checks that the parts reassemble to exactly the files `lean` reads when it
# imports a module, byte for byte, and that set.json lists every part with its sha256.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd); t=$(mktemp -d); trap 'rm -rf "$t"' EXIT
commit=0123456789ab0123456789ab0123456789ab0123
root=.lake/build/lib/lean pkg=.lake/packages/b/.lake/build/lib/lean
mkdir -p "$t/lib/$root/A" "$t/lib/$pkg" "$t/lib/.lake/build/ir" "$t/lib/.lake/packages/c"
for f in A.olean A.olean.server A.olean.private A.ir.sig A.ir A/C.olean; do head -c 3000 /dev/urandom > "$t/lib/$root/$f"; done
head -c 2000 /dev/urandom > "$t/lib/$pkg/B.olean"
# what lean does not read on import stays out: the server's .ilean, Lake's traces and hashes, C, and any
# .olean outside a build tree (package c has no build at all)
for f in A.ilean A.trace A.olean.hash A.ir.trace; do echo x > "$t/lib/$root/$f"; done
echo x > "$t/lib/.lake/build/ir/A.c"; echo x > "$t/lib/.lake/packages/c/D.olean"
echo '{"name":"t","toolchain":{"version":"v4.36.0"},"root":{},"packages":[]}' > "$t/set.json"

PART_BYTES=1024 "$here/scripts/pack.sh" "$t/lib" "$t/set.json" "$commit" "$t/out"

want=$(printf '%s\n' "$root"/A.ir "$root"/A.ir.sig "$root"/A.olean "$root"/A.olean.private "$root"/A.olean.server \
  "$root"/A/C.olean "$pkg"/B.olean | LC_ALL=C sort)
diff <(echo "$want") <(cat "$t"/out/t.tar.zst.part* | zstd -dc | tar -tf -)   # exactly these, in sorted order
mkdir "$t/x" && cat "$t"/out/t.tar.zst.part* | zstd -dc | tar -xf - -C "$t/x"
while read -r f; do cmp "$t/lib/$f" "$t/x/$f"; done <<< "$want"

python3 -I - "$t/out/t.set.json" "$t/out" "$commit" <<'EOF'
import hashlib, json, os, sys
s = json.load(open(sys.argv[1])); d = sys.argv[2]
assert s['builder_commit'] == sys.argv[3]
assert s['name'] == 't' and s['toolchain'] == {'version': 'v4.36.0'}
files = sorted(f for f in os.listdir(d) if '.part' in f)
assert [p['file'] for p in s['parts']] == files and len(files) > 1, files
for p in s['parts']:
    assert hashlib.sha256(open(os.path.join(d, p['file']), 'rb').read()).hexdigest() == p['sha256'], p
assert sorted(os.listdir(d)) == sorted(files + ['t.set.json'])
EOF

refused() { if PART_BYTES=1024 "$here/scripts/pack.sh" "$@" 2> "$t/err"; then echo "packed: $*"; exit 1; fi
            grep -q '^pack: ' "$t/err" || { cat "$t/err"; exit 1; }; }
refused "$t/lib" "$t/set.json" 0123456 "$t/o1"                 # a short builder commit
refused "$t/out" "$t/set.json" "$commit" "$t/o2"               # no build tree
refused "$t/lib" "$t/set.json" "$commit" "$t/out"              # an output directory that is not empty
echo ok
