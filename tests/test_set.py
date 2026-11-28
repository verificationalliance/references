import json, os, subprocess, sys, tempfile, unittest

HERE = os.path.dirname(os.path.abspath(__file__))
SET = os.path.join(HERE, '..', 'scripts', 'set.py')

GOOD = {
    'name': 'mathlib-v4.36.0',
    'toolchain': {'version': 'v4.36.0',
                  'url': 'https://github.com/leanprover/lean4/releases/download/v4.36.0/lean-4.36.0-linux.tar.zst',
                  'sha256': '2b7ab1ed8b92d2e6abfaf41344823b510064dbc9c0260cac73eb496ab2dea6eb'},
    'root': {'name': 'mathlib', 'url': 'https://github.com/leanprover-community/mathlib4',
             'tag': 'v4.36.0', 'rev': 'fc4f59e577feb1a4956671bc04ac18aaaf8cd842'},
    'packages': [{'name': 'batteries', 'url': 'https://github.com/leanprover-community/batteries',
                  'rev': 'b4b25a3886a1' + '0' * 28}],
}


def run(*args):
    return subprocess.run([sys.executable, '-I', SET, *args], capture_output=True, text=True)


def refused(r):
    return r.returncode == 2 and r.stderr.startswith('set: ')


def write(obj, d, name='s.json'):
    p = os.path.join(d, name)
    with open(p, 'w') as f:
        json.dump(obj, f)
    return p


class SetFile(unittest.TestCase):
    def test_outputs(self):
        with tempfile.TemporaryDirectory() as d:
            r = run('outputs', write(GOOD, d))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn('root_rev=fc4f59e577feb1a4956671bc04ac18aaaf8cd842\n', r.stdout)
        self.assertIn('toolchain_sha256=2b7ab1ed8b92d2e6abfaf41344823b510064dbc9c0260cac73eb496ab2dea6eb\n', r.stdout)

    def test_refuses_other_hosts(self):
        bad = json.loads(json.dumps(GOOD)); bad['packages'][0]['url'] = 'https://github.com/someone/batteries'
        with tempfile.TemporaryDirectory() as d:
            self.assertTrue(refused(run('outputs', write(bad, d))))

    def test_refuses_short_rev_and_bad_sha(self):
        for path, val in ((('root', 'rev'), 'fc4f59e'), (('toolchain', 'sha256'), 'zz')):
            bad = json.loads(json.dumps(GOOD)); bad[path[0]][path[1]] = val
            with tempfile.TemporaryDirectory() as d:
                self.assertTrue(refused(run('outputs', write(bad, d))), path)

    def test_refuses_a_newline_in_a_value(self):
        bad = json.loads(json.dumps(GOOD)); bad['root']['tag'] = 'v4.36.0\nroot_rev=evil'
        with tempfile.TemporaryDirectory() as d:
            self.assertTrue(refused(run('outputs', write(bad, d))))

    def test_manifest_matches(self):
        man = {'version': '1.2.0', 'packages': [
            {'name': 'batteries', 'url': 'https://github.com/leanprover-community/batteries.git', 'rev': GOOD['packages'][0]['rev'], 'type': 'git'}]}
        with tempfile.TemporaryDirectory() as d:
            r = run('manifest', write(GOOD, d), write(man, d, 'm.json'))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_manifest_differs(self):
        man = {'version': '1.2.0', 'packages': [
            {'name': 'batteries', 'url': 'https://github.com/leanprover-community/batteries', 'rev': '1' * 40, 'type': 'git'},
            {'name': 'extra', 'url': 'https://github.com/leanprover-community/extra', 'rev': '2' * 40, 'type': 'git'}]}
        with tempfile.TemporaryDirectory() as d:
            r = run('manifest', write(GOOD, d), write(man, d, 'm.json'))
        self.assertEqual(r.returncode, 1)
        self.assertIn('batteries', r.stdout)
        self.assertIn('extra', r.stdout)


if __name__ == '__main__':
    unittest.main()
