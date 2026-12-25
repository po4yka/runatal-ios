#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 ]]; then
  echo "Usage: $0 <ios-output-dir> [android-output-dir]" >&2
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec python3 - "$ROOT_DIR/TranslationCuration/source/translation" "$@" <<'PY'
import json
import os
import sys
from contextlib import ExitStack
from pathlib import Path
from tempfile import TemporaryDirectory

source = Path(sys.argv[1]).resolve(strict=True)
names = """
dataset_manifest source_manifest old_norse_lexicon proto_norse_lexicon
paradigm_tables grammar_rules name_adaptations fallback_templates
younger_phrase_templates elder_attested_forms runic_corpus_refs erebor_tables
gold_examples gold_corpus
""".split()
assets = {}
for name in names:
    filename = name + ".json"
    data = (source / filename).read_bytes()
    json.loads(data)
    assets[filename] = data

targets = [Path(arg).resolve() for arg in sys.argv[2:]]
for target in targets:
    if target == source or source in target.parents or target in source.parents:
        sys.exit(f"Output overlaps the source directory: {target}")
    for filename in assets:
        path = target / filename
        if path.is_symlink() or (path.exists() and not path.is_file()):
            sys.exit(f"Unsafe output file: {path}")

# Stage both mirrors on their destination volumes before replacing any files.
with ExitStack() as stack:
    updates = []
    for target in targets:
        target.mkdir(parents=True, exist_ok=True)
        if target.samefile(source):
            sys.exit(f"Output is the source directory: {target}")
        stage = Path(stack.enter_context(TemporaryDirectory(dir=target)))
        for filename, data in assets.items():
            path = target / filename
            new = stage / filename
            new.write_bytes(data)
            backup = None
            if path.exists():
                backup = stage / (filename + ".previous")
                backup.write_bytes(path.read_bytes())
            updates.append((path, new, backup))

    published = []
    try:
        for path, new, backup in updates:
            os.replace(new, path)
            published.append((path, backup))
    except BaseException:
        for path, backup in reversed(published):
            if backup is None:
                path.unlink(missing_ok=True)
            else:
                os.replace(backup, path)
        raise

for target in targets:
    print(f"Exported {len(assets)} translation assets to {target}")
PY
