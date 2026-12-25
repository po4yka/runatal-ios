#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/../.."
source_dir=TranslationCuration/source/translation
diff -qr "$source_dir" RunicQuotes/Resources/Translation
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/scripts" "$scratch/TranslationCuration/source" "$scratch/ios"
cp scripts/export-translation-assets.sh "$scratch/scripts/"
cp -R "$source_dir" "$scratch/TranslationCuration/source/"
cd "$scratch"
exporter=./scripts/export-translation-assets.sh

expect_failure() {
  if "$exporter" "$@" 2>/dev/null; then
    echo "Unexpected export success: $*" >&2
    exit 1
  fi
}

ln -s "$source_dir" alias
expect_failure "$source_dir"
expect_failure alias
"$exporter" ios android
diff -qr "$source_dir" ios
diff -qr "$source_dir" android
cp ios/gold_examples.json ios/unrelated.json
"$exporter" ios
cmp ios/unrelated.json ios/gold_examples.json

# A bad second destination or incomplete input must not change the first mirror.
cp ios/gold_examples.json ios/dataset_manifest.json
mkdir -p blocked/gold_corpus.json
expect_failure ios blocked
cmp ios/dataset_manifest.json ios/gold_examples.json
mv "$source_dir/gold_corpus.json" "$scratch/"
expect_failure ios
cmp ios/dataset_manifest.json ios/gold_examples.json
