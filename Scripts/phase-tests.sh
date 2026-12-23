#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# A gate tests only its own phase (design doc, Standards). Prints, one per line, the test suites
# declared or extended in the test files added or changed since the last `Phase N:` commit (committed, staged,
# unstaged or new). A changed Swift file without tests of its own is a helper, and brings every suite of its test
# target. With no `Phase N:` commit yet, every test file counts. Swift Testing names a test `Module.Suite/test()`, so
# verify.sh turns these names into a --filter.
#
#   Scripts/phase-tests.sh [--root DIR] [--since REV]   the suites, and the base commit on standard error
#   Scripts/phase-tests.sh --self-test                  prove the selection on a fixture repository
set -euo pipefail

root=${0:A:h:h}
since=
self_test=0
while (( $# )); do
    case $1 in
        --root) root=${2:A}; shift ;;
        --since) since=$2; shift ;;
        --self-test) self_test=1 ;;
        *) print -u2 "phase-tests.sh: unknown option $1"; exit 2 ;;
    esac
    shift
done

# Whether the file $1 declares tests.
has_tests() { grep -qE '^[[:space:]]*@(Test|Suite)' "$1" }

# Reads changed files, and prints those with tests; for a helper file, every file with tests in its target.
test_files() {
    local file other
    while read -r file; do
        [[ -f $file ]] || continue
        if has_tests "$file"; then
            print -r -- "$file"
        else
            # Engine/Tests/<target>/…
            find "${(j:/:)${(s:/:)file}[1,3]}" -name '*.swift' | while read -r other; do
                if has_tests "$other"; then print -r -- "$other"; fi
            done
        fi
    done
}

# The suite names in the changed test files of the repository at $1, from base $2 (empty: every file).
suites() {
    local repository=$1 base=$2
    cd "$repository"
    {
        if [[ -n $base ]]; then
            git diff --name-only "$base" -- Engine/Tests
            git ls-files --others --exclude-standard -- Engine/Tests
        else
            find Engine/Tests -name '*.swift' 2>/dev/null
        fi
    } | grep '\.swift$' | sort -u | test_files | sort -u | while read -r file; do
        grep -hoE '^[[:space:]]*(@Suite(\([^)]*\))?[[:space:]]+)?(struct|extension|final class|enum) [A-Za-z0-9_]+' "$file" \
            | awk '{print $NF}'
    done | sort -u || true  # grep finds nothing when no test file changed: an empty list, not an error
}

# The last `Phase N:` commit of the repository at $1, or nothing when there is none.
last_phase_commit() {
    git -C "$1" log -1 --format=%H --extended-regexp --grep='^Phase [0-9]+: ' 2>/dev/null || true
}

if (( self_test )); then
    fixture=$(mktemp -d)
    trap 'rm -rf "$fixture"' EXIT
    git -C "$fixture" init -q
    git -C "$fixture" config user.name fixture
    git -C "$fixture" config user.email fixture@example.invalid
    suite() { mkdir -p "$fixture/${1:h}"; print "import Testing\n@Suite(\"${2%Tests}\")\nstruct $2 { @Test func check() {} }" > "$fixture/$1" }
    expect() {
        local found=${(j: :)${(f)"$(suites "$fixture" "$(last_phase_commit "$fixture")")"}}
        [[ $found == "$1" ]] || { print -u2 "self-test: $2: expected '$1', found '$found'"; exit 1 }
    }
    suite Engine/Tests/ATests/A.swift ATests
    suite Engine/Tests/BTests/B.swift BTests
    mkdir -p "$fixture/Engine/Tests/Support" && print 'struct Helper {}' > "$fixture/Engine/Tests/Support/Helper.swift"
    git -C "$fixture" add -A && git -C "$fixture" commit -qm "Start"
    expect "ATests BTests" "with no Phase commit every test file counts"
    git -C "$fixture" commit -q --allow-empty -m "Phase 0: project foundation"
    expect "" "nothing changed since the Phase commit"
    print '// changed' >> "$fixture/Engine/Tests/ATests/A.swift"
    git -C "$fixture" commit -qam "Work after the phase"
    print '// changed' >> "$fixture/Engine/Tests/Support/Helper.swift"
    suite Engine/Tests/CTests/C.swift CTests
    expect "ATests CTests" "a committed change and a new file count; an unchanged one and a target without tests do not"
    print 'struct Stage {}' > "$fixture/Engine/Tests/BTests/Stage.swift"
    suite Engine/Tests/BTests/More/D.swift DTests
    git -C "$fixture" add -A && git -C "$fixture" commit -qm "Phase 1: a helper"
    expect "" "nothing changed since the next Phase commit"
    print '// changed' >> "$fixture/Engine/Tests/BTests/Stage.swift"
    expect "BTests DTests" "a changed helper file brings every suite of its test target, and of no other"
    print "phase-tests.sh: self-test passed: changed test files, and whole targets for changed helpers"
    exit 0
fi

[[ -n $since ]] && since=$(git -C "$root" rev-parse --verify "$since^{commit}") || since=$(last_phase_commit "$root")
print -u2 "phase-tests.sh: base ${since:+${since[1,9]}}${since:-none (no Phase commit yet: every test file counts)}"
suites "$root" "$since"
