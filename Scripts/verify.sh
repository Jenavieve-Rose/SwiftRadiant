#!/bin/zsh
# SPDX-License-Identifier: GPL-2.0-or-later
#
# The phase gate's one command (design doc, Standards): the checks that need no build, all at once; Debug and
# Release builds for arm64 from nothing with no warnings; then the phase's tests only, the suites in the test
# files added or changed since the last `Phase N:` commit (Scripts/phase-tests.sh), once optimised with Metal
# validation and once under Thread Sanitizer. Any failure stops the script with a non-zero status.
#
#   Scripts/verify.sh               the phase's tests: each phase tests only what it completed
#   Scripts/verify.sh --since REV   the tests changed since REV instead of the last phase commit
#   Scripts/verify.sh --all         every test, and the app's Release build
#   Scripts/verify.sh --long        also run tests tagged .long
#   Scripts/verify.sh --sanitizer-only   leave out the optimised run, when the same tests already passed in it
#   Scripts/verify.sh --skip NAME   leave out a suite that doesn't need to run again; the summary names it
#
# Retail-data tests run when SWIFTRADIANT_FAKK2_DATA or "Heavy Metal - FAKK 2/fakk" above the project holds the
# game; otherwise they are skipped, which the summary reports.
set -euo pipefail

root=${0:A:h:h}
cd "$root"
build_root="$root/build/verify"
# Always from nothing: an incremental build doesn't repeat the warnings of files it doesn't compile again.
rm -rf "$build_root"
mkdir -p "$build_root/checks"

scope=phase
since=()
long=0
optimised_run=1
left_out=()
while (( $# )); do
    case $1 in
        --all) scope=all ;;
        --long) long=1 ;;
        --sanitizer-only) optimised_run=0 ;;
        --skip) left_out+=("$2"); shift ;;
        --since) since=(--since "$2"); shift ;;
        *) print "verify.sh: unknown option $1" >&2; exit 2 ;;
    esac
    shift
done
(( long )) && export SWIFTRADIANT_LONG=1 || unset SWIFTRADIANT_LONG

step() { print -P "\n%B==> $1%b" }

# Runs a build and fails if it prints a warning. Some Swift diagnostics stay warnings even when the
# package treats all of them as errors.
build() {
    "$@" 2>&1 | tee "$build_root/build.log"
    # SwiftPM prints one line about its own build graph for the bundle that holds the Metal library; it says
    # nothing about our code and nothing here can turn it off.
    if grep 'warning: ' "$build_root/build.log" \
        | grep -qv 'missing creator for mutated node: .*_RadiantRenderer\.bundle/Contents/MacOS'; then
        print "The build has warnings." >&2
        exit 1
    fi
}

# The checks that need no build. Each is independent of the others, so they run at once.
check_lint() { swift format lint --strict --recursive Engine/Package.swift Engine/Sources Engine/Tests App }
check_imports() { Scripts/check-imports.sh --self-test && Scripts/check-imports.sh }
check_upstream() { Scripts/check-upstream.sh --self-test && Scripts/check-upstream.sh }
check_gating() { Scripts/check-game-gating.sh --self-test && Scripts/check-game-gating.sh }
check_targets() { Scripts/check-test-targets.sh && Scripts/phase-tests.sh --self-test }
check_generated() {
    local script
    for script in entities symbols script_commands; do python3 "Reference/$script.py" --check || return 1; done
}
check_project() {
    # XcodeGen writes paths relative to the project, so regenerate in place against a saved copy.
    local committed="$build_root/committed-project"
    cp -R SwiftRadiant.xcodeproj "$committed"
    xcodegen generate --quiet --spec project.yml
    if ! diff -r -q "$committed" SwiftRadiant.xcodeproj -x xcuserdata -x project.xcworkspace; then
        rm -rf SwiftRadiant.xcodeproj && mv "$committed" SwiftRadiant.xcodeproj
        print "SwiftRadiant.xcodeproj is stale: run 'xcodegen generate' and commit the result."
        return 1
    fi
}
typeset -A checks=(
    lint "Lint (swift-format --strict)"
    imports "Imports are Apple frameworks only"
    upstream "Copied files match Docs/UPSTREAM.md"
    gating "No view or tool names a game"
    targets "No target skips tests"
    generated "Generated files are as their scripts write them"
    project "Xcode project matches project.yml"
)
typeset -A running
for name in ${(k)checks}; do
    ( set +e; "check_$name" ) > "$build_root/checks/$name.log" 2>&1 &
    job=$!  # zsh doesn't expand $! in an assignment to an array's element
    running[$name]=$job
done
failed=()
for name in ${(ok)checks}; do
    wait $running[$name] || failed+=($name)
    step "$checks[$name]"
    cat "$build_root/checks/$name.log"
done
if (( ${#failed} )); then
    print "\nverify.sh: failed checks: ${(j:, :)failed}" >&2
    exit 1
fi

step "The phase's tests"
filter=()
if [[ $scope == phase ]]; then
    suites=(${(f)"$(Scripts/phase-tests.sh $since)"})
    if (( ${#suites} == 0 )); then
        print "No test file changed since the last phase commit: only the checks and builds run."
    else
        filter=(--filter "\\.(${(j:|:)suites})/")
        print "Phase tests: ${(j:, :)suites}"
    fi
fi

package=(--package-path Engine --arch arm64)
# -enable-testing lets the optimised tests reach internal declarations.
optimised=($package --configuration release -Xswiftc -enable-testing)

step "Engine package build and tests (debug, arm64)"
build swift build $package --build-tests --scratch-path "$build_root/swiftpm-debug"

step "Engine package build and tests (release, arm64)"
build swift build $optimised --build-tests --scratch-path "$build_root/swiftpm-release"

step "radianttool runs"
tool_directory=$(swift build $optimised --scratch-path "$build_root/swiftpm-release" --show-bin-path)
tool_banner=$("$tool_directory/radianttool")
print "$tool_banner"
[[ $tool_banner == "SwiftRadiant 0.1.0" ]]

configurations=(Debug)
[[ $scope == all ]] && configurations+=(Release)
for configuration in $configurations; do
    step "App build ($configuration, arm64)"
    build xcodebuild -quiet -project SwiftRadiant.xcodeproj -scheme SwiftRadiant -configuration "$configuration" \
        -destination 'platform=macOS,arch=arm64' -derivedDataPath "$build_root/DerivedData" build
done

skip=()
for name in $left_out; do skip+=(--skip "\\.$name/"); done
package_log="$build_root/package-tests.log"
# The tests that fail when something takes too long.
timed="EditorSessionCorpusTests/(speed|issues)|DragSpeedTests/"
if [[ $scope == all || ${#filter} -gt 0 ]]; then
    if (( optimised_run )); then
        step "Engine package tests, optimised, with Metal API and shader validation"
        MTL_DEBUG_LAYER=1 MTL_SHADER_VALIDATION=1 swift test $optimised \
            --scratch-path "$build_root/swiftpm-release" --skip-build $filter --skip "$timed" $skip 2>&1 | tee "$package_log"

        # Beside other tests these would measure how busy the Mac is.
        if [[ $scope == all || " $suites " == *" "(EditorSessionCorpusTests|DragSpeedTests)" "* ]]; then
            step "Tests of speed, by themselves"
            swift test $optimised --scratch-path "$build_root/swiftpm-release" --skip-build --no-parallel \
                --filter "$timed" $skip 2>&1 | tee -a "$package_log"
        fi
    fi

    step "Engine package tests under Thread Sanitizer, optimised"
    # Every phase gate runs its tests once with data-race detection. The variable skips the tests of speed.
    SWIFTRADIANT_SANITIZER=1 swift test $optimised --scratch-path "$build_root/swiftpm-thread-sanitizer" --sanitize=thread $filter $skip 2>&1 |
        tee -a "$package_log"
fi

step "Summary"
if [[ -f $package_log ]]; then
    grep -E 'Test run with' "$package_log" || true
    (( ${#left_out} )) && print "Left out as asked: ${(j:, :)left_out}"
    print "Skipped package tests: $(grep -c '" skipped' "$package_log" || true)"
fi
print "verify.sh ($scope${SWIFTRADIANT_LONG:+, long}): all steps passed."
