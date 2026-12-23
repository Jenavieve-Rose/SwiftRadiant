#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Files copied from another repository are tracked in Docs/UPSTREAM.md, one table row each:
# | `file here` | `Repository:file there` | `commit` | kind | what changed |. The kind is `verbatim` (must equal
# the original at that commit) or `adapted` (changed here). Checks:
#
#   1. Every row names a file that exists here and in its repository at its commit.
#   2. A `verbatim` file has not been edited here.
#   3. A file that looks copied (five or more shared lines of 30 characters with a file of the same name, the
#      projects' own prefixes aside) has a row.
#   4. Drift: the original changed after the row's commit. Reported for review, and an error only with
#      --strict: port the change if it applies, then move the row's commit forward.
#
#   Scripts/check-upstream.sh [--strict]    check; SWIFTRADIANT_UPSTREAMS is the folder that holds the
#                                           repositories' folders, or the one above this project's folder
#   Scripts/check-upstream.sh --self-test   prove the checks on a fixture
set -euo pipefail
exec python3 -I - "${0:A:h:h}" "$@" <<'PYTHON'
import hashlib, os, re, shutil, subprocess, sys, tempfile
from pathlib import Path

ROW = re.compile(r'^\|\s*`([^`]+)`\s*\|\s*`(\w+):([^`]+)`\s*\|\s*`([0-9a-f]{7,40})`\s*\|\s*(verbatim|adapted)\s*\|')
REPOSITORIES = {
    'SwiftFAKK2': 'SwiftFAKK2_Mac/SwiftF.A.K.K.2',
    'SwiftQuake3': 'Quake3_Mac/SwiftQuake3',
    'SwiftQuake2': 'Quake2_Mac/SwiftQuake2',
    'SwiftQuake': 'Quake_Mac/SwiftQuake',
}
PREFIXES = re.compile('FAKK|Radiant|Quake3|Quake')
EXCLUDED = ('.xcodeproj/', 'Docs/', 'build/')
SHARED_LINES_FOR_A_COPY = 5


def git(repository, *arguments):
    """A git command's output, or nothing if it fails."""
    result = subprocess.run(['git', '-C', str(repository), *arguments], capture_output=True)
    return result.stdout if result.returncode == 0 else None


def tree(repository, commit):
    """The files of a commit, as path to blob hash; nothing if the commit isn't there."""
    listing = git(repository, 'ls-tree', '-r', '-z', commit)
    if listing is None:
        return None
    entries = (entry.split('\t', 1) for entry in listing.decode().split('\0') if entry)
    return {path: details.split()[2] for details, path in entries}


def blob_hash(data):
    """The hash git gives a file's contents."""
    return hashlib.sha1(b'blob %d\0' % len(data) + data).hexdigest()


def rows(root):
    """The rows of Docs/UPSTREAM.md as (here, repository, path there, commit, kind)."""
    table = root / 'Docs' / 'UPSTREAM.md'
    return [match.groups() for match in map(ROW.match, table.read_text().splitlines()) if match]


def files_here(root):
    """The files git tracks or would track, without generated ones."""
    names = git(root, 'ls-files', '-co', '--exclude-standard').decode().splitlines()
    return [name for name in names if not any(part in name for part in EXCLUDED) and (root / name).is_file()]


def long_lines(data):
    """The lines long enough to show that a file was copied."""
    return {line.strip() for line in data.decode(errors='replace').splitlines() if len(line.strip()) >= 30}


def plain_name(path):
    """A file's name without the projects' own prefixes."""
    return PREFIXES.sub('', Path(path).name)


def unlisted_copies(root, listed, sources):
    """Files without a row that share many lines with a file of the same name in a tracked commit."""
    names = {}
    for (repository, commit), files in sources.items():
        for path, blob in files.items():
            names.setdefault(plain_name(path), []).append((repository, path, blob))
    for name in files_here(root):
        if name in listed:
            continue
        mine = long_lines((root / name).read_bytes())
        for repository, path, blob in names.get(plain_name(name), []):
            if len(mine & long_lines(git(repository, 'cat-file', 'blob', blob))) >= SHARED_LINES_FOR_A_COPY:
                yield True, f'{name}: looks copied from {path} but has no UPSTREAM.md row'
                break


def check(root, upstreams, strict):
    """Returns the problems found, as (is_error, message)."""
    problems, sources, heads, table = [], {}, {}, rows(root)
    for here, name, there, commit, kind in table:
        if name not in REPOSITORIES:
            problems.append((True, f'{here}: its row names an unknown repository, {name}'))
            continue
        repository = upstreams / REPOSITORIES[name]
        if (repository, commit) not in sources:
            sources[repository, commit] = tree(repository, commit) or {}
            heads[repository] = tree(repository, 'HEAD') or {}
        original = sources[repository, commit].get(there)
        if not (root / here).exists():
            problems.append((True, f'{here}: has a row but does not exist here'))
        elif original is None:
            problems.append((True, f'{here}: its row names {there} at {commit}, which {repository} does not have'))
        else:
            if kind == 'verbatim' and blob_hash((root / here).read_bytes()) != original:
                problems.append((True, f'{here}: edited here, but its row says verbatim '
                                       '(make it adapted and say what changed)'))
            if heads[repository].get(there) != original:
                problems.append((strict, f'{here}: {name} changed {there} after {commit}: '
                                         'review, port, move the commit'))
    return problems + list(unlisted_copies(root, {row[0] for row in table}, sources))


def make_fixture(work):
    """An upstream repository with two files, and a copy of one of them listed as verbatim."""
    upstream, copy = work / REPOSITORIES['SwiftFAKK2'], work / 'copy'
    lines = ''.join(f'echo "line {i} of a script long enough to count as shared"\n' for i in range(8))
    for path, text in [('Scripts/tool.sh', lines), ('Engine/FAKKThing.swift', '// ' + lines)]:
        (upstream / path).parent.mkdir(parents=True, exist_ok=True)
        (upstream / path).write_text(text)
    for repository in (upstream, copy):
        subprocess.run(['git', 'init', '-q', str(repository)], check=True)
    commit_all(upstream, 'base')
    commit = git(upstream, 'rev-parse', '--short', 'HEAD').decode().strip()
    for folder in ('Docs', 'Scripts', 'Engine'):
        (copy / folder).mkdir()
    shutil.copy(upstream / 'Scripts/tool.sh', copy / 'Scripts/tool.sh')
    (copy / 'Docs/UPSTREAM.md').write_text(
        f'| `Scripts/tool.sh` | `SwiftFAKK2:Scripts/tool.sh` | `{commit}` | verbatim | Nothing |\n')
    return upstream, copy


def commit_all(repository, message):
    """Commits everything in a fixture repository."""
    author = ('-c', 'user.name=f', '-c', 'user.email=f@example.invalid')
    git(repository, 'add', '-A')
    git(repository, *author, 'commit', '-qm', message)


def expect(found, wanted, what):
    """Stops unless a message contains the wanted text, or there are no messages when none is wanted."""
    messages = [message for _, message in found]
    if (not any(wanted in message for message in messages)) if wanted else messages:
        sys.exit(f'self-test: {what}: expected {wanted or "nothing"}, found {messages}')


def self_test():
    """An edited verbatim file, an unlisted copy and upstream drift are each reported."""
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        upstream, copy = make_fixture(work)
        expect(check(copy, work, False), None, 'a clean copy')
        (copy / 'Scripts/tool.sh').write_text('echo edited\n')
        expect(check(copy, work, False), 'Scripts/tool.sh: edited here', 'an edited verbatim file')
        shutil.copy(upstream / 'Scripts/tool.sh', copy / 'Scripts/tool.sh')
        shutil.copy(upstream / 'Engine/FAKKThing.swift', copy / 'Engine/RadiantThing.swift')
        expect(check(copy, work, False), 'Engine/RadiantThing.swift: looks copied', 'an unlisted copy')
        (copy / 'Engine/RadiantThing.swift').unlink()
        with open(upstream / 'Scripts/tool.sh', 'a') as changed:
            changed.write('echo fixed upstream\n')
        commit_all(upstream, 'fix')
        drift = check(copy, work, False)
        expect(drift, 'SwiftFAKK2 changed Scripts/tool.sh', 'upstream drift')
        if any(is_error for is_error, _ in drift) or not all(e for e, _ in check(copy, work, True)):
            sys.exit('self-test: drift must be an error only with --strict')
        print(f'check-upstream.sh: self-test passed: {drift[0][1]}')


root = Path(sys.argv[1])
if '--self-test' in sys.argv:
    self_test()
    sys.exit(0)
upstreams = Path(os.environ.get('SWIFTRADIANT_UPSTREAMS', root.parents[1]))
problems = check(root, upstreams, '--strict' in sys.argv)
for is_error, message in problems:
    print(f'check-upstream.sh: {"error" if is_error else "drift"}: {message}', file=sys.stderr)
if any(is_error for is_error, _ in problems):
    sys.exit(1)
print(f'check-upstream.sh: {len(rows(root))} copied files tracked, {len(problems)} changed upstream since.')
PYTHON
