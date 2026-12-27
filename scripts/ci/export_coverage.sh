#!/bin/bash
set -euo pipefail

suite=${1:?Expected xcode or ui}
products="$DERIVED_DATA_PATH/Build/Products/Debug-iphonesimulator"
app="$products/RunicQuotes.app/RunicQuotes.debug.dylib"
profile="$REPORTS_DIR/$suite-coverage.profdata"
objects=("$app")
case "$suite" in
    xcode)
        # Use the bundle that executes the widget code in tests.
        objects+=(-object "$products/RunicQuotes.app/PlugIns/RunicQuotesWidgetTests.xctest/RunicQuotesWidgetTests")
        first="$RUNNER_TEMP/core.profdata"
        report=coverage.lcov
        ;;
    ui)
        first="$RUNNER_TEMP/ui.profdata"
        report=ui-coverage.lcov
        ;;
    *) echo "Unknown coverage suite: $suite" >&2; exit 1 ;;
esac

second="$DERIVED_DATA_PATH/Build/ProfileData/$CI_SIMULATOR_UDID/Coverage.profdata"
xcrun llvm-profdata merge -sparse "$first" "$second" -o "$profile"
args=("${objects[@]}" -instr-profile="$profile" -ignore-filename-regex='.*/(SourcePackages|RunicQuotesWidgetTests)/.*')
xcrun llvm-cov export -format=lcov "${args[@]}" > "$report"
if [ "$suite" = xcode ]; then
    xcrun llvm-cov report "${args[@]}" > "$REPORTS_DIR/xcode-coverage-details.txt"
    xcrun llvm-cov export -summary-only "${args[@]}" > "$REPORTS_DIR/xcode-coverage-summary.json"
    python3 scripts/ci/coverage_summary.py "$REPORTS_DIR/xcode-coverage-summary.json" \
        "Xcode coverage summary" > "$REPORTS_DIR/xcode-coverage-summary.md"
fi
