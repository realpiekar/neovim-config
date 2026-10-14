#!/usr/bin/env bash
set -euo pipefail

command=${1:-}
project=$(sed -E 's|(/nvim/tree-sitter-[^/]+).*|\1|' <<< "$PWD")
case "$command" in
  generate) result=src ;;
  build) result=parser.so ;;
  *) exec "$TREE_SITTER" "$@" ;;
esac

source_checksum() {
  printf '%s\n' "$TREE_SITTER" "$*" "${PWD#"$project"}"
  cc --version
  cd "$project"
  find . -type f -print0 | sort -z | xargs -0 sha256sum
}

kept=$CACHE/parsers/$(source_checksum "$@" | sha256sum | cut -c 1-64)
if [ ! -d "$kept" ]; then
  "$TREE_SITTER" "$@"
  partial=$(mktemp -d "$CACHE/parsers/partial.XXXXXX")
  cp -r "$result" "$partial/"
  mv -T "$partial" "$kept" || rm -rf "$partial"
  exit
fi
touch "$kept"
rm -rf "$result"
cp -r "$kept/$result" "$result"
