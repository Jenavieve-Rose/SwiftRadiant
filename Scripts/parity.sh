#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Compares SwiftRadiant's compilers with the references Reference/build.py makes.
#
#   Scripts/parity.sh --game fakk2 [--map swamp1]   the same bytes as fakktool at Reference/fakk2.commit
#   Scripts/parity.sh --game quake|quake2|quake3    id's own tools build a small room, the same twice
set -euo pipefail
exec python3 -B "${0:A:h:h}/Reference/parity.py" "$@"
