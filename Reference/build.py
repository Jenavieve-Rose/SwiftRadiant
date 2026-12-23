#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Build id Software's map tools for arm64: the references SwiftRadiant's compilers are compared with.

Each game's tools are copied out of the source folders beside this repository into Reference/build/source,
patched with Reference/patches/<game>/*.patch in name order, and compiled with -ffp-contract=off, so fused
multiply-add can't hide a floating-point difference. The source folders are only read, and nothing built here
is linked into or copied into SwiftRadiant.

    python3 Reference/build.py                 build what has changed
    python3 Reference/build.py quake2          build one game's tools
    python3 Reference/build.py --clean         remove Reference/build first

SWIFTRADIANT_ID_TOOLS names the folder that holds the source folders, when they aren't beside the repository.
"""
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

HERE = Path(__file__).resolve().parent
BUILD = HERE / 'build'
FLAGS = ['-arch', 'arm64', '-O2', '-ffp-contract=off', '-fno-strict-aliasing', '-fwrapv', '-w']
C_FLAGS = ['-x', 'c', '-std=gnu89', '-fcommon', '-include', str(HERE / 'prefix.h')]
CPP_FLAGS = ['-x', 'c++', '-std=gnu++98']
# prefix.h defines `long` as a 32-bit type, so no other type may be spelled with it. On this Mac, as with the
# compiler id used, `long double` is a double. macOS declares malloc in stdlib.h.
SPELLINGS = ((rb'\blong[ \t]+int\b', b'long'), (rb'\blong[ \t]+double\b', b'double'),
             (rb'<malloc\.h>', b'<stdlib.h>'))
FUSED_MULTIPLY_ADD = ('fmadd', 'fmsub', 'fnmadd', 'fnmsub')


@dataclass(frozen=True)
class Tool:
    """One of id's programs: where its files are inside the game's source folder, and how it is compiled."""
    name: str
    folder: str
    files: str
    shared: dict
    flags: tuple = ()


@dataclass(frozen=True)
class Game:
    """One game's source folder, the parts of it that are copied, and its tools."""
    source: str
    copied: tuple
    tools: tuple


# id's makefiles build only qbsp3 with double-precision vectors (DOUBLEVEC_T).
QUAKE_COMMON = 'bspfile cmdlib mathlib'
GAMES = {
    'quake': Game('Quake-Tools-master', ('qutils',), (
        Tool('qbsp', 'qutils/QBSP',
             'brush csg4 map merge nodraw outside portals qbsp region solidbsp surfaces tjunc writebsp',
             {'qutils/COMMON': QUAKE_COMMON}),
        Tool('light', 'qutils/LIGHT', 'entities light ltface threads trace', {'qutils/COMMON': QUAKE_COMMON}),
        Tool('vis', 'qutils/VIS', 'flow soundpvs vis', {'qutils/COMMON': QUAKE_COMMON}),
    )),
    'quake2': Game('Quake-2-Tools-master', ('bsp', 'common'), (
        Tool('qbsp3', 'bsp/qbsp3',
             'brushbsp csg faces glfile leakfile map nodraw portals prtfile qbsp3 textures tree writebsp',
             {'common': 'bspfile cmdlib mathlib polylib scriplib threads'}, ('-DDOUBLEVEC_T',)),
        Tool('qvis3', 'bsp/qvis3', 'flow qvis3', {'common': 'bspfile cmdlib mathlib scriplib threads'}),
        Tool('qrad3', 'bsp/qrad3', 'lightmap patches qrad3 trace',
             {'common': 'bspfile cmdlib lbmlib mathlib polylib scriplib threads'}),
    )),
    'quake3': Game('Quake-III-Arena-master', ('q3map', 'common', 'libs', 'code/bspc', 'code/botlib',
                                              'code/qcommon', 'code/game', 'code/cgame', 'code/ui',
                                              'code/client', 'code/renderer'), (
        Tool('q3map', 'q3map',
             'brush brush_primit bsp facebsp fog glfile leakfile light light_trace lightmaps lightv map mesh '
             'misc_model nodraw patch portals prtfile shaders soundv surface terrain tjunction tree vis '
             'visflow writebsp',
             {'common': 'aselib bspfile cmdlib imagelib mathlib mutex polylib scriplib threads trilib'},
             ('-Dstrlwr=strlower',)),
        Tool('bspc', 'code/bspc',
             '_files aas_areamerging aas_cfg aas_create aas_edgemelting aas_facemerging aas_file aas_gsubdiv '
             'aas_map aas_prunenodes aas_store be_aas_bspc brushbsp bspc csg glfile l_bsp_ent l_bsp_hl l_bsp_q1 '
             'l_bsp_q2 l_bsp_q3 l_bsp_sin l_cmd l_log l_math l_mem l_poly l_qfiles l_threads l_utils leakfile '
             'map map_hl map_q1 map_q2 map_q3 map_sin nodraw portals textures tree',
             {'code/botlib': 'be_aas_bspq3 be_aas_cluster be_aas_move be_aas_optimize be_aas_reach be_aas_sample '
                             'l_libvar l_precomp l_script l_struct',
              'code/qcommon': 'cm_load cm_patch cm_test cm_trace md4 unzip'},
             ('-DLINUX', '-DBSPC', '-Dstricmp=strcasecmp')),
    )),
}


def tool_sources():
    """The folder that holds id's source folders."""
    return Path(os.environ.get('SWIFTRADIANT_ID_TOOLS', HERE.parents[1])).resolve()


def patches(game):
    """A game's patches, in the order they are applied."""
    return sorted((HERE / 'patches' / game).glob('*.patch'))


def stamp(game):
    """One SHA-256 over everything a game's build depends on, so a change to any of it rebuilds the game."""
    digest = hashlib.sha256()
    files = [HERE / 'build.py', HERE / 'prefix.h', *patches(game)]
    for part in GAMES[game].copied:
        files += sorted(path for path in (tool_sources() / GAMES[game].source / part).rglob('*') if path.is_file())
    for path in files:
        digest.update(str(path.name).encode() + b'\0' + path.read_bytes())
    return digest.hexdigest()


def export(game, source):
    """Copies a game's tools into Reference/build/source and applies the patches.

    id's files end their lines with CR LF or LF; the copies all use LF, so the patches apply to both. SPELLINGS
    are replaced in every file.
    """
    origin = tool_sources() / GAMES[game].source
    if not origin.is_dir():
        sys.exit(f'build.py: no source folder at {origin} (set SWIFTRADIANT_ID_TOOLS)')
    shutil.rmtree(source, ignore_errors=True)
    for part in GAMES[game].copied:
        for path in (origin / part).rglob('*'):
            if path.suffix.lower() in ('.c', '.h', '.cpp') and path.is_file():
                copy = source / path.relative_to(origin)
                copy.parent.mkdir(parents=True, exist_ok=True)
                text = path.read_bytes().replace(b'\r\n', b'\n')
                for spelling, replacement in SPELLINGS:
                    text = re.sub(spelling, replacement, text)
                copy.write_bytes(text)
    for patch in patches(game):
        # Outside any repository, so git applies the paths below the copy; inside this one it would skip them.
        subprocess.run(['git', 'apply', str(patch)], check=True, cwd=source,
                       env=dict(os.environ, GIT_CEILING_DIRECTORIES=str(source.parent)))


def source_file(folder, name):
    """A tool's source file, in whichever case its folder uses, as C or C++."""
    for path in folder.iterdir():
        if path.stem.lower() == name.lower() and path.suffix.lower() in ('.c', '.cpp'):
            return path
    sys.exit(f'build.py: no {name}.c in {folder}')


def compile_file(job):
    """Compiles one file. Returns the compiler's messages if it fails."""
    path, output, flags = job
    output.parent.mkdir(parents=True, exist_ok=True)
    language = CPP_FLAGS if path.suffix == '.cpp' else C_FLAGS
    result = subprocess.run(['clang', *FLAGS, *language, *flags, '-c', str(path), '-o', str(output)],
                            capture_output=True, text=True)
    return f'{path.name}:\n{result.stderr}' if result.returncode else None


def compile_jobs(tool, source, objects):
    """The files of a tool to compile: source, object file and flags."""
    folders = {tool.folder: tool.files, **tool.shared}
    flags = [*tool.flags, *(f'-I{source / folder}' for folder in folders)]
    return [(source_file(source / folder, name), objects / tool.name / f'{name}.o', flags)
            for folder, names in folders.items() for name in names.split()]


def check_no_fused_multiply_add(program):
    """Fails if a program contains a fused multiply-add instruction."""
    listing = subprocess.run(['otool', '-tV', str(program)], check=True, capture_output=True, text=True).stdout
    fused = [line for line in listing.splitlines() if any(f'\t{op}\t' in line for op in FUSED_MULTIPLY_ADD)]
    if fused:
        sys.exit(f'build.py: {program.name} has {len(fused)} fused multiply-add instructions, first: {fused[0]}')


def build(game):
    """Builds a game's tools into Reference/build/<game>, unless nothing they depend on has changed."""
    output, source, objects = BUILD / game, BUILD / 'source' / game, BUILD / 'objects' / game
    current, wanted = output / 'build.stamp', stamp(game)
    if current.exists() and current.read_text() == wanted:
        print(f'build.py: {game} is current')
        return
    shutil.rmtree(output, ignore_errors=True)
    export(game, source)
    jobs = {tool.name: compile_jobs(tool, source, objects) for tool in GAMES[game].tools}
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        failures = [text for text in pool.map(compile_file, sum(jobs.values(), [])) if text]
    if failures:
        sys.exit('\n'.join(failures) + f'\nbuild.py: {len(failures)} files of {game} did not compile')
    output.mkdir(parents=True)
    for name, files in jobs.items():
        linker = 'clang++' if any(path.suffix == '.cpp' for path, _, _ in files) else 'clang'
        subprocess.run([linker, '-arch', 'arm64', *(str(path) for _, path, _ in files), '-o', str(output / name)],
                       check=True)
        check_no_fused_multiply_add(output / name)
    current.write_text(wanted)
    print(f'build.py: {game}: built {", ".join(jobs)} with {len(patches(game))} patches, '
          'no fused multiply-add instructions')


def main(arguments):
    """Builds the games named in the arguments, or all of them."""
    if '--clean' in arguments:
        shutil.rmtree(BUILD, ignore_errors=True)
    games = [argument for argument in arguments if argument != '--clean'] or list(GAMES)
    if unknown := [game for game in games if game not in GAMES]:
        sys.exit(f'build.py: unknown game {unknown[0]}; choose from {", ".join(GAMES)}')
    for game in games:
        build(game)


if __name__ == '__main__':
    main(sys.argv[1:])
