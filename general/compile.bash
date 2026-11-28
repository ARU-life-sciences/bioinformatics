#!/usr/bin/env bash
# Compile every Typst tutorial in the repository to PDF.
#
#   bash general/compile.bash                # compile everything
#   bash general/compile.bash blast fetch    # compile only these tutorials
#
# A tutorial is any <section>/<name>/<name>.typ under general/ or fundamentals/;
# its PDF is written to <section>/<name>/pdf/<name>.pdf, which is where the
# website links point. Needs typst (https://github.com/typst/typst).

set -euo pipefail

# run from the repository root, wherever the script is called from
cd "$(dirname "$0")/.."

failed=()
for typ in general/*/*.typ fundamentals/*/*.typ; do
  dir=$(dirname "$typ")
  name=$(basename "$typ" .typ)

  # only <name>/<name>.typ files are tutorials
  [ "$(basename "$dir")" = "$name" ] || continue
  # if names were given on the command line, only compile those
  if [ "$#" -gt 0 ] && [[ ! " $* " =~ " $name " ]]; then continue; fi
  # skip empty placeholder files
  [ -s "$typ" ] || { echo "Skipping $name (empty)"; continue; }

  echo "Compiling $typ"
  mkdir -p "$dir/pdf"
  if ! (cd "$dir" && typst compile --root ../../ "$name.typ" "pdf/$name.pdf"); then
    failed+=("$typ")
  fi
done

if [ "${#failed[@]}" -gt 0 ]; then
  echo "Failed to compile: ${failed[*]}" >&2
  exit 1
fi
echo "All done."
