#!/usr/bin/env bash
set -euo pipefail
input=
output_dir=
path_only=false
while getopts 'f:t:vp' flag; do
  case "$flag" in
    f) input=$OPTARG ;;
    t) output_dir=$OPTARG ;;
    p) path_only=true ;;
    v) ;;
    *) exit 2 ;;
  esac
done
[[ -f "$input" ]] || { printf 'Expected -f INPUT.md\n' >&2; exit 2; }
if [[ -z "$output_dir" ]]; then output_dir=$(mktemp -d); fi
output="$(realpath "$output_dir")/out.html"
args=()
bib="${input%.*}.bib"
if [[ -f "$bib" ]]; then args+=("$bib"); fi
just --justfile "$HOME/.pandoc/justfile" compile-html "$input" "$output" "${args[@]}" >&2
if "$path_only"; then printf '%s\n' "$output"; else cat "$output"; fi
