#!/usr/bin/env bash
set -euo pipefail

nvim_version=$1 tree_sitter_version=$2 fzf_version=$3
download=$CACHE/download

published_checksum() {
  curl -fsSL "https://api.github.com/repos/$1/releases/tags/$2" \
    | jq -er --arg name "$3" '.assets[] | select(.name == $name) | .digest | ltrimstr("sha256:")'
}

install_release() {
  local folder=$CACHE/$1 unpack=$2 repository=$3 version=$4 asset=$5 checksum
  [ ! -d "$folder" ] || return 0
  echo "download $asset $version"
  rm -rf "$download"
  mkdir "$download" "$download/unpacked"
  checksum=$(published_checksum "$repository" "$version" "$asset")
  curl -fsSL -o "$download/$asset" "https://github.com/$repository/releases/download/$version/$asset"
  echo "$checksum  $download/$asset" | sha256sum --check
  "$unpack" "$download/$asset" "$download/unpacked"
  mv "$download/unpacked" "$folder"
  rm -rf "$download"
}

unpack_archive() {
  tar -xzf "$1" -C "$2"
}

unpack_nvim() {
  tar -xzf "$1" -C "$2" --strip-components 1
}

unpack_tree_sitter() {
  gunzip -c "$1" > "$2/tree-sitter"
  chmod +x "$2/tree-sitter"
}

remove_other_versions() {
  find "$CACHE" -mindepth 1 -maxdepth 1 -type d ! -name parsers \
    ! -name "nvim-$nvim_version" ! -name "tree-sitter-$tree_sitter_version" ! -name "fzf-$fzf_version" -exec rm -rf {} +
}

mkdir -p "$CACHE/parsers"
exec 9> "$CACHE/lock"
flock 9
install_release "nvim-$nvim_version" unpack_nvim neovim/neovim "$nvim_version" nvim-linux-x86_64.tar.gz
install_release "tree-sitter-$tree_sitter_version" unpack_tree_sitter \
  tree-sitter/tree-sitter "$tree_sitter_version" tree-sitter-linux-x64.gz
install_release "fzf-$fzf_version" unpack_archive junegunn/fzf "$fzf_version" "fzf-${fzf_version#v}-linux_amd64.tar.gz"
remove_other_versions
find "$CACHE/parsers" -mindepth 1 -maxdepth 1 -mtime +60 -exec rm -rf {} +
