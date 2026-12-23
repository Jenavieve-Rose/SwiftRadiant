#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Compare SwiftRadiant's compilers with the references (run it with Scripts/parity.sh --game <game>).

fakk2:   compiles `swamp1` and `homes2evil` from Ritual's map sources with radianttool, and with fakktool at the
         commit in Reference/fakk2.commit. The two files must have the same bytes. fakktool's output is
         kept in Reference/captures, so it is compiled once.
quake, quake2, quake3: compiles a small room with id's own tools, twice. Every stage must succeed and give the
         same bytes both times. SwiftRadiant's compilers join the comparison in the phases that add them.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import hashlib
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

import build

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
CAPTURES = HERE / 'captures'
FAKK2_MAPS = {
    'swamp1': ('swamp1/swamp1.bak', ['-noextra']),
    'homes2evil': ('homes2evil/homes2evil.map', ['-farplane', '3500', '-oldvis']),
}
# The room's stages: a tool and its options before the map's name.
ROOM_STAGES = {
    'quake': [('qbsp', []), ('light', []), ('vis', [])],
    'quake2': [('qbsp3', []), ('qvis3', []), ('qrad3', [])],
    'quake3': [('q3map', []), ('q3map', ['-vis']), ('q3map', ['-light']), ('bspc', ['-bsp2aas'])],
}
ROOM_FOLDERS = {'quake': 'quake/id1/maps', 'quake2': 'quake2/baseq2/maps', 'quake3': 'quake3/baseq3/maps'}


def run(arguments, **options):
    """Runs a program and stops with its messages if it fails."""
    result = subprocess.run([str(argument) for argument in arguments], capture_output=True, text=True,
                            errors='replace', **options)
    if result.returncode:
        sys.exit(f'parity.py: {" ".join(map(str, arguments))} failed ({result.returncode}):\n'
                 f'{result.stdout[-3000:]}{result.stderr[-3000:]}')
    return result.stdout


def above_project(name, key):
    """A data folder: the environment's, or the one of that name beside this repository."""
    folder = Path(os.environ.get(key, ROOT.parent / name))
    if not folder.is_dir():
        sys.exit(f'parity.py: no folder at {folder} (set {key})')
    return folder


def fakktool():
    """fakktool at the pinned commit, built once from an export; its repository is only read."""
    commit = (HERE / 'fakk2.commit').read_text().strip()
    output = build.BUILD / 'fakk2' / commit[:7]
    tool = output / 'fakktool'
    if tool.exists():
        return tool, commit
    repository = Path(os.environ.get('SWIFTFAKK2_REPO', ROOT.parents[1] / 'SwiftFAKK2_Mac' / 'SwiftF.A.K.K.2'))
    source = build.BUILD / 'source' / 'fakk2'
    shutil.rmtree(source, ignore_errors=True)
    source.mkdir(parents=True)
    archive = subprocess.run(['git', '-C', str(repository), 'archive', commit], check=True, capture_output=True)
    subprocess.run(['tar', '-x', '-C', str(source)], input=archive.stdout, check=True)
    package = ['--package-path', source / 'Engine', '--configuration', 'release', '--product', 'fakktool']
    run(['swift', 'build', *package])
    output.mkdir(parents=True, exist_ok=True)
    shutil.copy2(Path(run(['swift', 'build', *package, '--show-bin-path']).strip()) / 'fakktool', tool)
    return tool, commit


def compare_fakk2(names):
    """Compiles each map with both tools and compares the bytes."""
    game = above_project('Heavy Metal - FAKK 2/fakk', 'SWIFTRADIANT_FAKK2_DATA')
    sources = above_project('Map Sources', 'SWIFTRADIANT_MAP_SOURCES')
    package = ['--package-path', ROOT / 'Engine', '--scratch-path', ROOT / 'build' / 'parity', '--configuration',
               'release', '--product', 'radianttool']
    run(['swift', 'build', *package])
    radianttool = Path(run(['swift', 'build', *package, '--show-bin-path']).strip()) / 'radianttool'
    tool, commit = fakktool()
    captures = CAPTURES / 'fakk2' / commit[:7]
    captures.mkdir(parents=True, exist_ok=True)

    def compare(name):
        """One map: fakktool's output, compiled once and kept, against ours."""
        source, options = FAKK2_MAPS[name]
        theirs, ours = captures / f'{name}.bsp', CAPTURES / 'fakk2' / f'{name}.bsp'
        if not theirs.exists():
            partial = captures / f'{name}.partial.bsp'
            run([tool, 'compile', sources / source, '-o', partial, '-game', game, *options])
            partial.rename(theirs)
        run([radianttool, 'compile', '--game', 'fakk2', sources / source, '-o', ours, '-data', game, *options])
        same_bytes(name, theirs.read_bytes(), ours.read_bytes())

    # A compile spends most of its time in visibility, whose last portals keep only a core or two busy.
    with ThreadPoolExecutor(2) as pool:
        list(pool.map(compare, names))


def same_bytes(name, theirs, ours):
    """Stops at the first difference between two files."""
    if theirs != ours:
        first = next((i for i, (a, b) in enumerate(zip(theirs, ours)) if a != b), min(len(theirs), len(ours)))
        sys.exit(f'parity.py: {name}: differs from byte {first} ({len(theirs)} and {len(ours)} bytes)')
    print(f'parity.py: {name}: {len(ours):,} equal bytes, SHA-256 {hashlib.sha256(ours).hexdigest()[:16]}')


def face(axis, side, low, high):
    """Three points of a box's face, in the order that makes its plane face outwards."""
    u, v = (axis + 1) % 3, (axis + 2) % 3
    points = []
    for du, dv in ((64, 0), (0, 0), (0, 64)) if side else ((0, 64), (0, 0), (64, 0)):
        point = [0, 0, 0]
        point[axis], point[u], point[v] = (high if side else low)[axis], low[u] + du, low[v] + dv
        points.append('( {} {} {} )'.format(*point))
    return ' '.join(points)


def box(low, high, texture):
    """One brush: an axis-aligned box."""
    faces = [f'{face(axis, side, low, high)} {texture}' for axis in range(3) for side in (0, 1)]
    return '\n'.join(['{', *faces, '}'])


def room(texture):
    """A sealed room of six brushes with a pillar, a light and a player start."""
    walls = [((-272, -272, -16), (272, 272, 0)), ((-272, -272, 256), (272, 272, 272)),
             ((-272, -272, 0), (-256, 272, 256)), ((256, -272, 0), (272, 272, 256)),
             ((-256, -272, 0), (256, -256, 256)), ((-256, 256, 0), (256, 272, 256)),
             ((64, 64, 0), (128, 128, 256))]
    brushes = '\n'.join(box(low, high, texture) for low, high in walls)
    return (f'{{\n"classname" "worldspawn"\n{brushes}\n}}\n'
            '{\n"classname" "info_player_deathmatch"\n"origin" "-128 -128 32"\n}\n'
            '{\n"classname" "info_player_start"\n"origin" "-128 0 32"\n}\n'
            '{\n"classname" "light"\n"origin" "0 0 192"\n"light" "300"\n}\n')


def grey_picture():
    """A one-pixel PCX with a grey palette, for qrad3, which reads the game's palette from one."""
    header = struct.pack('<4B6H48xBBHH58x', 0x0a, 5, 1, 8, 0, 0, 0, 0, 1, 1, 0, 1, 1, 1)
    return header + b'\0' + b'\x0c' + bytes(value for level in range(256) for value in (level,) * 3)


def compile_room(game, work):
    """Runs a game's stages on the room in a game folder below `work`. Returns the files they made."""
    maps = Path(work) / ROOM_FOLDERS[game]
    maps.mkdir(parents=True)
    texture = {'quake': 'WALL 0 0 0 1 1', 'quake2': 'e1u1/wall 0 0 0 1 1 0 0 0',
               'quake3': 'base/wall 0 0 0 0.5 0.5 0 0 0'}[game]
    (maps / 'room.map').write_text(room(texture))
    if game == 'quake2':
        pictures = maps.parent / 'pics'
        pictures.mkdir()
        (pictures / 'colormap.pcx').write_bytes(grey_picture())
    if game == 'quake3':
        scripts = maps.parent / 'scripts'
        scripts.mkdir()
        (scripts / 'shaderlist.txt').write_text('room\n')
        (scripts / 'room.shader').write_text('textures/base/wall\n{\n\t{\n\t\tmap $lightmap\n\t}\n}\n')
    for tool, options in ROOM_STAGES[game]:
        name = maps / ('room.bsp' if tool in ('light', 'vis', 'qvis3', 'qrad3', 'bspc') else 'room')
        run([build.BUILD / game / tool, *options, name], cwd=maps, timeout=60)
    return {path.name: path.read_bytes() for path in sorted(maps.iterdir()) if path.suffix in ('.bsp', '.aas')}


def check_room(game):
    """Compiles the room twice with id's tools and requires the same files."""
    build.build(game)
    results = []
    for _ in range(2):
        with tempfile.TemporaryDirectory() as work:
            results.append(compile_room(game, work))
    wanted = {'room.bsp', 'room.aas'} if game == 'quake3' else {'room.bsp'}
    if missing := wanted - results[0].keys():
        sys.exit(f'parity.py: {game}: id\'s tools made no {", ".join(sorted(missing))}')
    for name in sorted(wanted):
        same_bytes(f'{game} {name}, compiled twice', results[0][name], results[1][name])


def main():
    """Runs one game's comparison."""
    parser = argparse.ArgumentParser(prog='parity.sh')
    parser.add_argument('--game', required=True, choices=['fakk2', *ROOM_STAGES])
    parser.add_argument('--map', choices=list(FAKK2_MAPS), help='only this map (fakk2)')
    arguments = parser.parse_args()
    if arguments.game == 'fakk2':
        compare_fakk2([arguments.map] if arguments.map else list(FAKK2_MAPS))
    else:
        check_room(arguments.game)


if __name__ == '__main__':
    main()
