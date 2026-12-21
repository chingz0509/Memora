#!/bin/zsh
set -euo pipefail
cd "${0:a:h}/../../.."
work=build/rooftop
src=Tools/Promo/Rooftop
dest=Launch/小红书-第四篇/天台新版
mkdir -p "$work" "$dest/图文"
flags=(-swift-version 5 -module-cache-path "$PWD/build/cache")
swiftc "${flags[@]}" "$src/main.swift" -o "$work/render"
"$work/render" --poster
if [[ "${1:-}" == --refresh || ! -s "$work/preview.png" || "$src/Panel.swift" -nt "$work/preview.png" ]]; then
  git archive v0.6.9 Sources | tar -x -C "$work"
  swiftc "${flags[@]}" -D PREVIEW "$work"/Sources/*.swift "$src/Panel.swift" -o "$work/panel"
  "$work/panel"
fi
"$work/render"
ffmpeg -v error -y -i "$work/page%d.png" -vf 'scale=390:520,tile=2x2:padding=8:color=0xd9d9d7' -frames:v 1 -q:v 2 "$dest/四图预览.jpg"
