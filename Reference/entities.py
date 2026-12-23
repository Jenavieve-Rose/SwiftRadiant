#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Write the entity definitions that come with SwiftRadiant from the QUAKED comments in id's GPL game code.

Each game gets one .def file in Engine/Sources/RadiantEntities/Resources, and each mission pack one with only the
classes it adds or changes. The words are id's; only their layout is made even. The source folders are only read.
Each class that the game draws with a model of its own also gets `model="..."` lines, which entity_models.py reads
from the same code.
fakk2.def isn't made here: it was written by hand, because Ritual's game code may not be copied.

    python3 Reference/entities.py              write the files
    python3 Reference/entities.py --check      fail if a file isn't what this would write

SWIFTRADIANT_PORTS names the folder that holds Quake_Mac, Quake2_Mac and Quake3_Mac, when it isn't two folders up.
"""
import os
from pathlib import Path
import re
import sys

import entity_models as models

ROOT = Path(__file__).resolve().parent.parent
PORTS = Path(os.environ.get('SWIFTRADIANT_PORTS', ROOT.parent.parent))
OUTPUT = ROOT / 'Engine/Sources/RadiantEntities/Resources'

QUAKE = 'Quake_Mac/quake-rerelease-qc-main'
QUAKE2_PACKS = 'Quake2_Mac/yquake2remaster-master/src/game'

GPL2_OR_LATER = 'GPL-2.0-or-later'
# The mission packs' game code was released later, under version 2 of the licence alone.
GPL2 = 'GPL-2.0-only'

# Template comments and headings that describe no class.
NOT_CLASSES = {'noclass', 'FUNCTIONS'}

# id wrote item_doubler over the ammo regenerator too, in bg_misc.c.
RENAMED_REPEATS = {('quake3', 'item_doubler'): 'item_ammoregen'}
# A slip in the text of Quake II's lifts, in g_func.c.
MISSPELLED = {'determoveinfoned': 'determined'}

# The spawn flags each Quake II mission pack gives a class of the base game. The shared source has the packs' code
# merged, so its comments mix the flags of both.
PACK_FLAGS = {
    'quake2-xatrix': {
        'monster_supertank': 'Ambush Trigger_Spawn Sight Powershield',
        'trigger_push': 'PUSH_ONCE PUSH_PLUS PUSH_RAMP',
        'target_spawner': '1 2 3 4 5 6',
    },
    'quake2-rogue': {
        'func_door_rotating': 'START_OPEN REVERSE CRUSHER NOMONSTER ANIMATED TOGGLE X_AXIS Y_AXIS x x x x x INACTIVE',
        'func_explosive': 'Trigger_Spawn ANIMATED ANIMATED_FAST INACTIVE',
        'func_rotating': 'START_ON REVERSE X_AXIS Y_AXIS TOUCH_PAIN STOP ANIMATED ANIMATED_FAST x x x x x ACCEL',
        'func_water': 'START_OPEN SMART',
        'monster_soldier': 'Ambush Trigger_Spawn Sight Blind',
        'monster_soldier_light': 'Ambush Trigger_Spawn Sight Blind',
        'monster_soldier_ss': 'Ambush Trigger_Spawn Sight Blind',
        'target_earthquake': 'SILENT',
        'target_laser': 'START_ON RED GREEN BLUE YELLOW ORANGE FAT WINDOWSTOP',
        'trigger_gravity': 'TOGGLE START_OFF',
        'trigger_multiple': 'MONSTER NOT_PLAYER TRIGGERED TOGGLE',
        'trigger_push': 'PUSH_ONCE START_OFF SILENT',
    },
}
# Ground Zero lets every item wait for a trigger.
ITEMS_THAT_WAIT = re.compile('(ammo|item|key|weapon)_')

# The classes each pack adds.
PACK_CLASSES = {
    'quake2-xatrix': """ammo_magslug ammo_trap func_object_repair item_quadfire key_green_key misc_amb4 misc_crashviper
        misc_nuke misc_transport misc_viper_missile monster_boss5 monster_chick_heat monster_fixbot monster_gekk
        monster_gladb monster_soldier_hypergun monster_soldier_lasergun monster_soldier_ripper rotating_light
        target_mal_laser weapon_boomer weapon_phalanx""",
    'quake2-rogue': """ammo_disruptor ammo_flechettes ammo_nuke ammo_prox ammo_tesla dm_dball_ball dm_dball_ball_start
        dm_dball_goal dm_dball_speed_change dm_dball_team1_start dm_dball_team2_start dm_tag_token func_door_secret2
        func_force_wall func_plat2 hint_path info_player_coop_lava info_teleport_destination item_compass
        ammo_nails item_doppleganger item_double item_ir_goggles item_sphere_defender item_sphere_hunter item_sphere_vengeance
        key_nuke key_nuke_container misc_nuke_core monster_carrier monster_daedalus monster_medic_commander
        monster_stalker monster_turret monster_widow monster_widow2 target_anger target_blacklight target_killplayers
        target_orb target_steam trap_flameshooter trigger_disguise trigger_teleport turret_invisible_brain
        weapon_nailgun weapon_heatbeam weapon_chainfist weapon_disintegrator weapon_etf_rifle weapon_plasmabeam weapon_proxlauncher""",
}

# Classes that id's comments leave out though its maps use them. These words are SwiftRadiant's.
OURS = {
    'weapon_nailgun': """/*QUAKED weapon_nailgun (.3 .3 1) (-16 -16 -16) (16 16 16) TRIGGER_SPAWN
The first name of weapon_etf_rifle, which the game puts in its place.
*/""",
    'weapon_heatbeam': """/*QUAKED weapon_heatbeam (.3 .3 1) (-16 -16 -16) (16 16 16) TRIGGER_SPAWN
The first name of weapon_plasmabeam, which the game puts in its place.
*/""",
    'ammo_nails': """/*QUAKED ammo_nails (.3 .3 1) (-16 -16 -16) (16 16 16) TRIGGER_SPAWN
The first name of ammo_flechettes, which the game puts in its place.
*/""",
    'item_botroam': """/*QUAKED item_botroam (.3 .3 1) (-16 -16 -16) (16 16 16)
A place that bots walk to when they have nothing better to do. Players never see it.
"weight" how much bots want to come here
*/""",
    'dm_dball_ball': """/*QUAKED dm_dball_ball (1 .5 .5) (-48 -48 -48) (48 48 48)
The ball of a deathball match.
*/""",
    'trap_flameshooter': """/*QUAKED trap_flameshooter (1 0 0) (-8 -8 -8) (8 8 8)
Shoots a jet of flame when it is triggered.
*/""",
}

QUAKED = re.compile(r'/\*[\s*]*QUAKED\s.*?\*/', re.S)
HEADER = re.compile(r'(\S+?)\s*\(([^)]*)\)\s*(\?|\([^)]*\)\s*\([^)]*\))\s*(.*)')


def even(comment):
    """Give one comment the usual layout: no asterisks in the margin, no space at the ends of lines.

    A comment that describes two classes becomes two.
    """
    lines = [line.rstrip() for line in comment[2:-2].replace('\r', '').split('\n')]
    lines = [re.sub(r'^\s*\*(?: |$)', '', line) if index else line.lstrip('* \t') for index, line in enumerate(lines)]
    parts = re.split(r'^\s*QUAKED\s+', '\n'.join(lines), flags=re.M)[1:]
    return [part.strip() for part in parts]


def comments(folder, pattern, game=''):
    """Read a folder's descriptions, by class name. The first of a name counts."""
    found = {}
    if not (PORTS / folder).is_dir():
        sys.exit(f'{PORTS / folder} is missing')
    for path in sorted((PORTS / folder).rglob(pattern)):
        for match in QUAKED.finditer(path.read_text('latin-1')):
            for text in even(match[0]):
                for wrong, right in MISSPELLED.items():
                    text = text.replace(wrong, right)
                header = HEADER.match(text.split('\n')[0])
                if not header or header[1] in NOT_CLASSES:
                    continue
                name = header[1]
                if name in found and (game, name) in RENAMED_REPEATS:
                    text = text.replace(name, RENAMED_REPEATS[game, name], 1)
                    name = RENAMED_REPEATS[game, name]
                found.setdefault(name, text)
    return found


def with_flags(text, flags):
    """Give a description other spawn flags."""
    first, _, rest = text.partition('\n')
    header = HEADER.match(first)
    return f'{header[1]} ({header[2]}) {header[3]} {flags}\n{rest}'.strip()


def pack2(pack, base, shared, base_models, shared_models):
    """The descriptions a Quake II mission pack adds or changes."""
    added = {name: shared[name] for name in PACK_CLASSES[pack].split() if name in shared}
    for name in PACK_CLASSES[pack].split():
        if name in OURS:
            added[name] = even(OURS[name])[0]
        elif name not in added:
            sys.exit(f'{pack}: no description of {name}')
    changed = {name: with_flags(base[name], flags) for name, flags in PACK_FLAGS[pack].items()}
    if pack == 'quake2-rogue':
        for name, text in base.items():
            if ITEMS_THAT_WAIT.match(name) and name not in added:
                changed.setdefault(name, with_flags(text, 'TRIGGER_SPAWN'))
    return models.with_models(added, shared_models) | models.with_models(changed, base_models)


def quake_files():
    """Quake's file and its mission packs'."""
    base = comments(f'{QUAKE}/quakec', '*.qc')
    folders = [('quake', PORTS / QUAKE / 'quakec')]
    found = models.quake(folders, base)
    yield 'quake', GPL2_OR_LATER, '1996-2022 id Software LLC', 'Quake', models.with_models(base, found)
    for pack, title in [('hipnotic', 'Scourge of Armagon'), ('rogue', 'Dissolution of Eternity')]:
        texts = comments(f'{QUAKE}/quakec_{pack}', '*.qc')
        merged = base | texts
        theirs = models.quake(folders + [(f'quake-{pack}', PORTS / QUAKE / f'quakec_{pack}')], merged)
        # A class is the pack's own when its words or its models differ.
        own = {n: t for n, t in merged.items() if base.get(n) != t or found.get(n) != theirs.get(n)}
        yield f'quake-{pack}', GPL2_OR_LATER, '1996-2022 id Software LLC', f'Quake: {title}', \
            models.with_models(own, theirs)


def files():
    """Every file's name, licence, copyright line, title and descriptions."""
    yield from quake_files()
    quake2 = comments('Quake2_Mac/Quake-2/game', '*.c')
    found = models.quake2(PORTS / 'Quake2_Mac/Quake-2/game', quake2)
    yield 'quake2', GPL2_OR_LATER, '1997-2001 Id Software, Inc.', 'Quake II', models.with_models(quake2, found)
    shared = comments(QUAKE2_PACKS, '*.c')
    for pack, title in [('quake2-xatrix', 'The Reckoning'), ('quake2-rogue', 'Ground Zero')]:
        theirs = models.quake2(PORTS / QUAKE2_PACKS, PACK_CLASSES[pack].split())
        yield pack, GPL2, 'ZeniMax Media Inc.', f'Quake II: {title}', pack2(pack, quake2, shared, found, theirs)
    quake3 = comments('Quake3_Mac/Quake-III-Arena/code/game', '*.c', game='quake3')
    quake3['item_botroam'] = even(OURS['item_botroam'])[0]
    found = models.quake3(PORTS / 'Quake3_Mac/Quake-III-Arena/code/game')
    yield 'quake3', GPL2_OR_LATER, '1999-2005 Id Software, Inc.', 'Quake III Arena', \
        models.with_models(quake3, found)


def main():
    check = '--check' in sys.argv[1:]
    stale = []
    for name, licence, owner, title, classes in files():
        text = f'// SPDX-License-Identifier: {licence}\n// Copyright (C) {owner}\n'
        text += f"// {title}: entity descriptions from id's game code. Written by Reference/entities.py.\n"
        text += ''.join(f'\n/*QUAKED {classes[key]}\n*/\n' for key in sorted(classes, key=str.lower))
        path = OUTPUT / f'{name}.def'
        if check:
            if not path.exists() or path.read_text() != text:
                stale.append(path.name)
        else:
            path.write_text(text)
            print(f'{path.name}: {len(classes)} classes')
    if stale:
        sys.exit(f'not what Reference/entities.py writes: {", ".join(stale)}')


if __name__ == '__main__':
    main()
