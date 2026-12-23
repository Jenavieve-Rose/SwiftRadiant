#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Views and editing tools ask the open game's profile what it offers; none of them tests which game is open
# (design doc, Architecture). This fails if their code names a game, in an identifier, an import or a string.
# Comments may name games.
#
#   Scripts/check-game-gating.sh              check the app, the interface, the editor and the renderer
#   Scripts/check-game-gating.sh --self-test  prove the check catches a planted name and ignores a comment
set -euo pipefail
root=${0:A:h:h}
exec python3 -I - "$root" "$@" <<'PYTHON'
import re, sys, tempfile
from pathlib import Path

GATED = ('App', 'Engine/Sources/RadiantInterface', 'Engine/Sources/RadiantEditor', 'Engine/Sources/RadiantRenderer')
GAME = re.compile(r'quake|fakk|heavy ?metal|alice|elite ?force|(?<![A-Za-z])ef2', re.IGNORECASE)
COMMENT = re.compile(r'"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*.*?\*/', re.DOTALL)


def without_comments(text):
    """The source with each comment blanked, keeping line numbers; strings stay."""
    def blank(match):
        found = match.group()
        return found if found.startswith('"') else re.sub(r'[^\n]', ' ', found)
    return COMMENT.sub(blank, text)


def problems(root):
    """Every line of gated code that names a game."""
    for folder in GATED:
        for path in sorted((root / folder).rglob('*')):
            if path.suffix in ('.swift', '.metal'):
                for number, line in enumerate(without_comments(path.read_text()).splitlines(), 1):
                    if GAME.search(line):
                        yield f'{path.relative_to(root)}:{number}: names a game; ask its profile instead: {line.strip()}'


def self_test():
    """A planted game test is found on its line, and a comment that names a game is not."""
    with tempfile.TemporaryDirectory() as work:
        view = Path(work) / 'App' / 'View.swift'
        view.parent.mkdir()
        view.write_text('// Quake III has patches.\n/* Alice\n too */\nlet a = "//"\n')
        if found := list(problems(Path(work))):
            sys.exit(f'self-test: comments were reported: {found}')
        view.write_text('// Quake III has patches.\nif game == .fakk2 { showTikis() }\nlet name = "Quake"\n')
        found = list(problems(Path(work)))
        if len(found) != 2 or not found[0].startswith('App/View.swift:2:'):
            sys.exit(f'self-test: expected lines 2 and 3, found {found}')
        print(f'check-game-gating.sh: self-test passed: {found[0]}')


if '--self-test' in sys.argv:
    self_test()
    sys.exit(0)
if found := list(problems(Path(sys.argv[1]))):
    sys.exit('\n'.join(found))
print('check-game-gating.sh: no view or tool names a game.')
PYTHON
