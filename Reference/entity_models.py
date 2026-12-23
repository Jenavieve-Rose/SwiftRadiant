#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Read from id's GPL game code which model each class of entity has.

A model is (path, spawn flags that must all be set, skin). The code is read where it says this plainly; where it
doesn't, the tables here give it, with the function that does. entities.py writes them as `model="..."` lines.
"""
import re
import sys

COMMENT = re.compile(r'("(?:\\.|[^"\\\n])*")|//[^\n]*|/\*.*?\*/', re.S)

QC_FUNCTION = re.compile(r'^[ \t]*void\s*\(\s*\)\s*(\w+)\s*=\s*(?:\[[^\]]*\]\s*)?(?=\{)', re.M)
QC_CONSTANT = re.compile(r'^\s*float\s+(\w+)\s*=\s*(\d+)\s*;', re.M)
QC_SETMODEL = re.compile(r'setmodel\s*\(\s*self\s*,\s*"([^"]+)"')
# if (self.spawnflags & A) {..} [else if (self.spawnflags & B) {..}] else {..}
QC_BRANCH = r'if\s*\(\s*self\.spawnflags\s*&\s*(\w+)\s*\)\s*\{([^{}]*)\}\s*else\s*'
QC_CHOICE = re.compile(QC_BRANCH + f'(?:{QC_BRANCH})?' + r'\{([^{}]*)\}')

C_FUNCTION = re.compile(r'^(?:static\s+)?void\s+(SP_\w+)\s*\([^)]*\)\s*(?=\{)', re.M)
C_SPAWN = re.compile(r'\{\s*"(\w+)",\s*(SP_\w+)\s*\}')
C_MODELS = [
    re.compile(r'\b(?:self|ent)->s\.modelindex\s*=\s*gi\.modelindex\s*\(\s*"([^"]+)"'),
    re.compile(r'\bgi\.setmodel\s*\(\s*(?:self|ent)\s*,\s*"([^"]+)"'),
    re.compile(r'\b(?:self|ent)->model\s*=\s*"([^"]+)"'),
]
C_CALL = re.compile(r'\b(SP_\w+)\s*\(\s*(?:self|ent)\s*\)')
C_SKIN = re.compile(r'->s\.skinnum\s*=\s*(\d+)')
C_SKIN_OF_CLASS = re.compile(
    r'if\s*\(\s*strcmp\(self->classname,\s*"(\w+)"\)\s*==\s*0\s*\)\s*\{?\s*self->s\.skinnum\s*=\s*(\d+);\s*\}?')

Q3_ITEM = re.compile(r'\{\s*"(\w+)",\s*(?:"[^"]*"|NULL),\s*\{\s*"([^"]+)"')


def boxes(*kinds):
    """item_weapon's lines: the later `if` wins, so it comes first."""
    return [(f'maps/b_{kind}{size}.bsp', bit | 8 * size, 0) for size in (1, 0) for kind, bit in kinds]


def statue(path):
    """The mission pack's knights: spawn flag 2 makes a statue, in the second skin."""
    return [(path, 2, 1), (path, 0, 0)]


# Classes whose code doesn't say it in one place, by the game whose code it is.
TABLE = {
    'quake': {
        # items.qc item_weapon
        'item_weapon': boxes(('rock', 2), ('nail', 4), ('shell', 1)),
        # items.qc item_sigil: the last of its four `if`s wins.
        'item_sigil': [(f'progs/end{n}.mdl', 1 << (n - 1), 0) for n in (4, 3, 2, 1)],
        # items.qc item_key1 and item_key2 choose by the world's type, not the entity: these are for type 0.
        'item_key1': [('progs/w_s_key.mdl', 0, 0)],
        'item_key2': [('progs/w_g_key.mdl', 0, 0)],
        # chthon.qc boss_awake, when it is triggered
        'monster_boss': [('progs/boss.mdl', 0, 0)],
        # misc.qc misc_explobox and misc_explobox2 set the model through self.mdl.
        'misc_explobox': [('maps/b_explob.bsp', 0, 0)],
        'misc_explobox2': [('maps/b_exbox2.bsp', 0, 0)],
    },
    'quake-hipnotic': {
        # hipdecoy.qc setup_decoy
        'monster_decoy': [('progs/player.mdl', 0, 0)],
        # hipholes.qc wallsprite: its model when the map names none.
        'wallsprite': [('progs/s_blood1.spr', 0, 0)],
    },
    'quake-rogue': {
        # knight.qc monster_knight, hknight.qc monster_hell_knight
        'monster_knight': statue('progs/knight.mdl'),
        'monster_hell_knight': statue('progs/hknight.mdl'),
        # tarbaby.qc monster_tarbaby: with no flag the skin is left to chance.
        'monster_tarbaby': [('progs/tarbaby.mdl', flags, skin) for flags, skin in ((8, 2), (4, 1), (2, 0), (0, 0))],
        # ogre.qc monster_ogre: OGRE_BOSS is 2.
        'monster_ogre': [('progs/ogre.mdl', 2, 1), ('progs/ogre.mdl', 0, 0)],
        # morph.qc monster_morph
        'monster_morph': [(f'progs/morph_{kind}.mdl', flags, 0) for kind, flags in (('az', 2), ('eg', 4), ('gr', 8))],
        # lavaman.qc lavaman_awake
        'monster_lava_man': [('progs/lavaman.mdl', 0, 0)],
    },
    'quake2': {
        # m_medic.c SP_monster_medic: the commander, of the mission pack, is told by its mass.
        'monster_medic': [('models/monsters/medic/tris.md2', 0, 0)],
        'monster_medic_commander': [('models/monsters/medic/tris.md2', 0, 2)],
        # The Reckoning's own m_chick.c SP_monster_chick: the merged source has Ground Zero's bitch2, which that pack
        # doesn't ship.
        'monster_chick_heat': [('models/monsters/bitch/tris.md2', 0, 3)],
        # turret.c SP_monster_turret: flag 16 is the machine gun, 32 the rockets.
        'monster_turret': [('models/monsters/turret/tris.md2', flags, skin)
                           for flags, skin in ((16, 1), (32, 2), (0, 0))],
    },
}
# g_spawn.c ED_CallSpawn puts these classes' newer names in their place.
ALIASES = {'weapon_nailgun': 'weapon_etf_rifle', 'ammo_nails': 'ammo_flechettes',
           'weapon_heatbeam': 'weapon_plasmabeam'}


def code(path):
    """A source file without its comments."""
    return COMMENT.sub(lambda match: match[1] or ' ', path.read_text('latin-1'))


def body(text, start):
    """The block in braces that begins at or after a place."""
    start = text.index('{', start)
    depth = 0
    for place in range(start, len(text)):
        depth += {'{': 1, '}': -1}.get(text[place], 0)
        if not depth:
            return text[start:place + 1]
    sys.exit('a function never ends')


def qc_code(folder):
    """A QuakeC folder's spawn functions and number constants."""
    functions, constants = {}, {}
    for path in sorted(folder.rglob('*.qc')):
        text = code(path)
        constants.update((name, int(value)) for name, value in QC_CONSTANT.findall(text))
        for match in QC_FUNCTION.finditer(text):
            functions[match[1]] = body(text, match.end())
    return functions, constants


def qc_models(name, text, constants):
    """The models a QuakeC spawn function sets."""
    choice = QC_CHOICE.search(text)
    if choice:
        flags = [constants[choice[1]], constants[choice[3]] if choice[3] else None, 0]
        paths = [QC_SETMODEL.search(part) if part is not None else None for part in (choice[2], choice[4], choice[5])]
        if paths[0] and paths[2]:
            return [(path[1], flag, 0) for path, flag in zip(paths, flags) if path]
    paths = set(QC_SETMODEL.findall(text))
    skins = set(re.findall(r'self\.skin\s*=\s*(\d+)', text))
    if len(paths) > 1 or (paths and len(skins) > 1):
        sys.exit(f'{name}: the code sets more than one model or skin; give it in entity_models.py')
    return [(path, 0, int(min(skins, default=0))) for path in paths]


def quake(folders, names):
    """The models of Quake's classes, from the code of the game and then of a mission pack over it."""
    functions, constants, table = {}, {}, {}
    for game, folder in folders:
        found, numbers = qc_code(folder)
        functions.update(found)
        constants.update(numbers)
        table.update(TABLE.get(game, {}))
    result = {}
    for name in names:
        if name in table:
            result[name] = table[name]
        elif name in functions:
            result[name] = qc_models(name, functions[name], constants)
    return {name: models for name, models in result.items() if models}


def c_code(folder):
    """A C folder's spawn functions, its spawn table and the models of its item list."""
    functions, spawns, items = {}, {}, {}
    for path in sorted(folder.rglob('*.[ch]')):
        text = code(path)
        spawns.update(C_SPAWN.findall(text))
        for match in C_FUNCTION.finditer(text):
            functions[match[1]] = body(text, match.end())
        if path.name == 'g_items.c':
            items = item_models(text)
    return functions, spawns, items


def item_models(text):
    """The world model of each class in g_items.c's item list: the seventh field of its entry."""
    start = re.search(r'\b(?:game)?itemlist\s*\[\s*\]\s*=', text)
    if not start:
        sys.exit('g_items.c has no item list')
    listed = body(text, start.end())
    result, depth, fields, field = {}, 0, [], ''
    for token in re.findall(r'"(?:\\.|[^"\\])*"|[{},]|[^"{},]+', listed):
        depth += {'{': 1, '}': -1}.get(token, 0)
        if depth == 2 and token == '{':
            fields, field = [], ''
        elif token == ',' and depth == 2 or token == '}' and depth == 1:
            fields.append(field.strip())
            field = ''
            if token == '}' and len(fields) > 6 and fields[0].startswith('"') and fields[6].startswith('"'):
                result[fields[0][1:-1]] = fields[6][1:-1]
        else:
            field += token
    return result


def spawned(name, function, functions):
    """The model and skin an SP_ function gives a class, following the SP_ functions it calls."""
    text = functions.get(function, '')
    own = [int(skin) for of, skin in C_SKIN_OF_CLASS.findall(text) if of == name]
    text = C_SKIN_OF_CLASS.sub('', text)
    paths = {path for pattern in C_MODELS for path in pattern.findall(text)}
    skins = set(own or (int(skin) for skin in C_SKIN.findall(text)))
    for called in C_CALL.findall(text):
        path, skin = spawned(name, called, functions)
        paths |= {path} - {None}
        skins = skins or {skin}
    if len(paths) > 1 or (paths and len(skins) > 1):
        sys.exit(f'{name}: the code sets more than one model or skin; give it in entity_models.py')
    return min(paths, default=None), min(skins, default=0)


def quake2(folder, names):
    """The models of Quake II's classes in one source folder."""
    functions, spawns, items = c_code(folder)
    result = {}
    for name in names:
        listed = ALIASES.get(name, name)
        if name.startswith('info_'):
            continue
        if name in TABLE['quake2']:
            result[name] = TABLE['quake2'][name]
        elif listed in items:
            result[name] = [(items[listed], 0, 0)] if items[listed] else []
        else:
            path, skin = spawned(name, spawns.get(name, f'SP_{name}'), functions)
            result[name] = [(path, 0, skin)] if path else []
    return {name: models for name, models in result.items() if models}


def quake3(folder):
    """The models of Quake III's items: world_model[0] in bg_misc.c's bg_itemlist."""
    return {name: [(path, 0, 0)] for name, path in Q3_ITEM.findall(code(folder / 'bg_misc.c'))}


def with_models(classes, models):
    """Give each description its `model` lines."""
    result = {}
    for name, text in classes.items():
        for path, flags, skin in models.get(name, []):
            text += f'\nmodel="{path}"' + (f' flags="{flags}"' if flags else '') + (f' skin="{skin}"' if skin else '')
        result[name] = text
    return result
