<!-- SPDX-License-Identifier: GPL-2.0-or-later -->
# The original tools, to compare with

SwiftRadiant's compilers are checked against the programs they follow. This folder builds those programs and
compares the results. Their source stays outside the repository and is only read.

- `build.py` compiles id Software's Quake, Quake II and Quake III map tools for arm64. They are built with
  `-ffp-contract=off`, so fused multiply-add can't hide a floating-point difference, and the script fails if one
  is found in a program. `prefix.h` gives them the 32-bit `long` they were written for.
- `patches/<game>/*.patch` are the changes id's source needs to run on a 64-bit Mac, applied in name order to the
  copy that is built. Each says what it corrects.
- `entities.py` writes the entity definitions of id's games from their game code, with `entity_models.py`; `symbols.py`
  builds our own symbols; `script_commands.py` writes the list of F.A.K.K.²'s script commands. With `--check` each says
  whether its files are what it would write, and `Scripts/verify.sh` runs that.
- `fakk2.commit` pins the SwiftF.A.K.K.² commit whose `fakktool` is F.A.K.K.²'s reference.
- `parity.py` compares, one game at a time: `Scripts/parity.sh --game <game>`. What it makes goes to `captures/`,
  which git ignores, like `build/`.

It needs the Xcode command-line tools and id's released source, unpacked beside this repository in the folders
their archives give: `Quake-Tools-master`, `Quake-2-Tools-master` and `Quake-III-Arena-master`.
`SWIFTRADIANT_ID_TOOLS` names another folder that holds them, and `SWIFTFAKK2_REPO` a SwiftF.A.K.K.² repository
somewhere else.

id's own makefile builds `qbsp3` with double-precision vectors, and so does `build.py`. The other tools use single
precision, as their makefiles do.
