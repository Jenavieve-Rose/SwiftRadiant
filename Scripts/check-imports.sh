#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# SwiftRadiant uses Apple frameworks and the Swift standard library
# only. Fails when any Swift file imports a module that is neither on the allow-list below nor one of this
# project's own modules, and names the file and line of each such import.
#
#   Scripts/check-imports.sh              check the package manifest, Engine sources and tests, and App
#   Scripts/check-imports.sh --self-test  prove the check catches a planted non-Apple import
set -euo pipefail

root=${0:A:h:h}

# One list for the whole project; add a framework here with the phase that first needs it.
apple_modules=(
    Swift Foundation Synchronization Observation Testing PackageDescription
    SwiftUI AppKit UniformTypeIdentifiers
    Metal MetalKit QuartzCore CoreGraphics ImageIO simd
    AVFAudio
    Compression CryptoKit OSLog os
)

# Every import in the Swift files under the given paths, one per line as "file:line:module".
imports() {
    grep -rnE --include='*.swift' '^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*((public|package|internal|fileprivate|private)[[:space:]]+)?import[[:space:]]' "$@" \
        | sed -E 's/^([^:]+:[0-9]+):.*import[[:space:]]+((struct|class|enum|protocol|func|var|let|typealias)[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*).*$/\1:\4/'
}

# Prints each disallowed import with its file and line, and returns non-zero if there is one.
check() {
    local own_modules=("${(@f)$(ls "$root/Engine/Sources")}" RadiantTestSupport)
    local allowed=($apple_modules $own_modules)
    local failed=0 location module
    for line in ${(f)"$(imports "$@")"}; do
        module=${line##*:}
        location=${line%:*}
        if (( ! ${allowed[(Ie)$module]} )); then
            print -u2 "$location: disallowed import of $module (not an Apple framework or a SwiftRadiant module)"
            failed=1
        fi
    done
    return $failed
}

if [[ ${1:-} == --self-test ]]; then
    scratch=$(mktemp -d)
    trap 'rm -rf "$scratch"' EXIT
    mkdir "$scratch/good" "$scratch/bad"
    print 'import Foundation\npublic import Metal\n@testable import RadiantFoundation\nimport Compression' \
        > "$scratch/good/Good.swift"
    print 'import Foundation\n\nimport SDL3' > "$scratch/bad/Bad.swift"
    check "$scratch/good" || { print -u2 "self-test: allowed imports were rejected"; exit 1 }
    if report=$(check "$scratch/bad" 2>&1); then
        print -u2 "self-test: a planted non-Apple import was not caught"
        exit 1
    fi
    if [[ $report != "$scratch/bad/Bad.swift:3: disallowed import of SDL3"* ]]; then
        print -u2 "self-test: the report does not name the file and line: $report"
        exit 1
    fi
    print "check-imports.sh: self-test passed: $report"
    exit 0
fi

check "$root/Engine/Package.swift" "$root/Engine/Sources" "$root/Engine/Tests" "$root/App"
print "check-imports.sh: every import is an Apple framework or a SwiftRadiant module."
