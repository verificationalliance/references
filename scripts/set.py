"""Reads a reference set (sets/<name>.json): what to build, pinned. Standard library only.

  set.py outputs SETFILE                 GitHub output lines for the build workflow
  set.py manifest SETFILE LAKE_MANIFEST  exit 0 when the manifest pins exactly the set's packages, else 1

A malformed set exits 2 with one line saying why."""
import json, re, sys

HOSTS = ('https://github.com/leanprover-community/', 'https://github.com/leanprover/')
REV = re.compile(r'[0-9a-f]{40}')
SHA = re.compile(r'[0-9a-f]{64}')
NAME = re.compile(r'[A-Za-z0-9][A-Za-z0-9._-]{0,99}')
TAG = re.compile(r'v[0-9]+\.[0-9]+\.[0-9]+(-rc[0-9]+)?')


def fail(why):
    print(f'set: {why}', file=sys.stderr); sys.exit(2)


def url(u, what):
    if not isinstance(u, str) or not u.startswith(HOSTS) or not re.fullmatch(r'https://github\.com/[A-Za-z0-9._/-]+', u):
        fail(f'{what}: not an official repository URL')
    return u.removesuffix('/').removesuffix('.git')


def load(path):
    try:
        with open(path) as f: s = json.load(f)
    except (OSError, ValueError): fail('cannot read the set')
    if not isinstance(s, dict) or set(s) != {'name', 'toolchain', 'root', 'packages'}: fail('unexpected keys')
    if not isinstance(s['name'], str) or not NAME.fullmatch(s['name']): fail('bad name')
    t, r, ps = s['toolchain'], s['root'], s['packages']
    if not isinstance(t, dict) or set(t) != {'version', 'url', 'sha256'}: fail('bad toolchain')
    if not isinstance(t['version'], str) or not TAG.fullmatch(t['version']): fail('bad toolchain version')
    if not isinstance(t['url'], str) or not t['url'].startswith('https://github.com/leanprover/lean4/releases/download/'): fail('bad toolchain url')
    if not isinstance(t['sha256'], str) or not SHA.fullmatch(t['sha256']): fail('bad toolchain sha256')
    if not isinstance(r, dict) or set(r) != {'name', 'url', 'tag', 'rev'}: fail('bad root')
    if not isinstance(r['name'], str) or not NAME.fullmatch(r['name']): fail('bad root name')
    if not isinstance(r['tag'], str) or not TAG.fullmatch(r['tag']): fail('bad root tag')
    if not isinstance(r['rev'], str) or not REV.fullmatch(r['rev']): fail('bad root rev')
    r['url'] = url(r['url'], 'root')
    if not isinstance(ps, list) or not ps: fail('no packages')
    seen = set()
    for p in ps:
        if not isinstance(p, dict) or set(p) != {'name', 'url', 'rev'}: fail('bad package')
        if not isinstance(p['name'], str) or not NAME.fullmatch(p['name']) or p['name'] in seen: fail('bad or repeated package name')
        if not isinstance(p['rev'], str) or not REV.fullmatch(p['rev']): fail(f"{p['name']}: bad rev")
        p['url'] = url(p['url'], p['name']); seen.add(p['name'])
    return s


def outputs(s):
    t, r = s['toolchain'], s['root']
    for k, v in (('name', s['name']), ('toolchain_version', t['version']), ('toolchain_url', t['url']), ('toolchain_sha256', t['sha256']),
                 ('root_url', r['url']), ('root_rev', r['rev']), ('root_tag', r['tag'])):
        print(f'{k}={v}')


def manifest(s, path):
    try:
        with open(path) as f: m = json.load(f)
        got = {p['name']: (p['url'].removesuffix('/').removesuffix('.git'), p['rev']) for p in m['packages']}
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        print('manifest: cannot read it'); return 1
    want = {p['name']: (p['url'], p['rev']) for p in s['packages']}
    diffs = [f'{n}: set has {want.get(n)}, manifest has {got.get(n)}' for n in sorted(set(want) | set(got)) if want.get(n) != got.get(n)]
    for d in diffs: print(d)
    return 1 if diffs else 0


def main(argv):
    if len(argv) == 3 and argv[1] == 'outputs': outputs(load(argv[2])); return 0
    if len(argv) == 4 and argv[1] == 'manifest': return manifest(load(argv[2]), argv[3])
    fail('usage: set.py outputs SETFILE | set.py manifest SETFILE LAKE_MANIFEST')


if __name__ == '__main__':
    sys.exit(main(sys.argv))
