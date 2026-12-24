#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Write the list of F.A.K.K.²'s script commands from SwiftF.A.K.K.²'s tables of them.

The list has only the commands' names, who answers each, and which of its words is a label or another command.
SwiftF.A.K.K.²'s repository is only read.

    python3 Reference/script_commands.py              write the file
    python3 Reference/script_commands.py --check      fail if the file isn't what this would write

SWIFTFAKK2_REPO names that repository, when it isn't in SwiftFAKK2_Mac beside this project's folder.
"""
import os
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
REPOSITORY = Path(os.environ.get('SWIFTFAKK2_REPO', ROOT.parents[1] / 'SwiftFAKK2_Mac' / 'SwiftF.A.K.K.2'))
TABLES = REPOSITORY / 'Engine/Sources/FAKKGameTables/Generated'
OUTPUT = ROOT / 'Engine/Sources/RadiantScripts/Resources/fakk2.commands'

# What the tables call the first word of a command that starts a thread there.
LABELS = {'label', 'labelName', 'thread', 'openthread', 'closethread', 'initthread'}
# These start one too, though the tables name the word differently.
MORE_LABELS = {'skipthread', 'pickup_thread'}
# Without a label, or with null, these start none.
NO_LABEL = {'skipthread'}
# Given to an entity it takes a label, but by itself the start of the names of the threads to end.
ENTITY_LABELS = {'killthread'}
# What the tables call the word that another command starts with.
COMMANDS = {'command', 'token1'}
# These give that command to the entity that got them, and the others to the thread.
SAME_ENTITY = {'ifskill'}

HEADER = """\
// SPDX-License-Identifier: GPL-2.0-or-later
// The commands of F.A.K.K.²'s scripts. Written by Reference/script_commands.py: change that, not this file.
// After a command's name:
//   thread       a thread answers it, so it can stand without an entity
//   variable     a variable answers it, only when it is written as here
//   label        its first word is a label
//   entitylabel  the same, but only when an entity gets it
//   none         that label can be left out, or be null
//   then=N       another command starts with its Nth word
//   same         and that one is for the same entity
"""

EVENT = re.compile(
    r'static let (\w+) = EventDefinition\(\s*number: \d+, name: "((?:[^"\\]|\\.)*)", flags: [^:]*,'
    r'\s*format: "[^"]*",\s*arguments: "((?:[^"\\]|\\.)*)"')


def answers(owner):
    """Return the names of the events that a class answers itself."""
    text = (TABLES / f'Classes/{owner}Classes.swift').read_text()
    name = {'Scriptmaster': 'scriptThread', 'Scriptvariable': 'scriptVariable', 'Listener': 'listener'}[owner]
    body = text.split(f'let {name}Responses: [ResponseRecord] = [')[1].split('\n    ]')[0]
    return set(re.findall(r'ResponseRecord\(\.(\w+),', body))


def commands():
    """Return the file's lines, one for each command, in the order of the alphabet."""
    threads = answers('Scriptmaster') | answers('Listener')
    variables = answers('Scriptvariable')
    found = {}
    for path in sorted((TABLES / 'Events').glob('*.swift')):
        text = path.read_text()
        events = EVENT.findall(text)
        if len(events) != text.count('= EventDefinition('):
            sys.exit(f'{path.name} has declarations that this script can\'t read')
        for symbol, name, arguments in events:
            name, words = name.replace('\\"', '"').replace('\\\\', '\\'), arguments.split()
            known = found.setdefault(name.lower(), {'name': name, 'roles': set()})
            roles = known['roles']
            if symbol in threads:
                roles.add('thread')
            if symbol in variables:
                roles.add('variable')
                known['name'] = name
            if name.lower() in ENTITY_LABELS:
                roles.add('entitylabel')
            elif name.lower() in MORE_LABELS or words[:1] and words[0] in LABELS:
                roles.add('label')
            if name.lower().startswith(('if', 'vector_if')):
                start = next(index for index, word in enumerate(words, 1) if word in COMMANDS)
                roles.add(f'then={start}')
            if name.lower() in NO_LABEL:
                roles.add('none')
            if name.lower() in SAME_ENTITY:
                roles.add('same')
    missing = (MORE_LABELS | ENTITY_LABELS | SAME_ENTITY) - set(found)
    if missing:
        sys.exit(f'the tables have no {", ".join(sorted(missing))}')
    return [' '.join([entry['name'], *sorted(entry['roles'])]) for _, entry in sorted(found.items())]


def main():
    text = HEADER + '\n'.join(commands()) + '\n'
    if '--check' in sys.argv[1:]:
        if not OUTPUT.exists() or OUTPUT.read_text() != text:
            sys.exit(f'{OUTPUT.name} is not what this script writes')
        print(f'{OUTPUT.name}: as written')
        return
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    OUTPUT.write_text(text)
    print(f'{OUTPUT.name}: {len(text.splitlines()) - len(HEADER.splitlines())} commands')


if __name__ == '__main__':
    main()
