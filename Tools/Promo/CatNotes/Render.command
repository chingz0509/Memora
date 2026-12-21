#!/bin/zsh
set -euo pipefail
cd "${0:a:h}/../../.."
dir=Launch/小红书-第四篇/小猫手记
mkdir -p "$dir/配图" build/catnotes
swiftc -O -module-cache-path "$PWD/build/cache" Tools/Promo/CatNotes/main.swift -o build/catnotes/print
build/catnotes/print
ffmpeg -v error -nostdin -y -pattern_type glob -i "$dir/配图/*.png" -vf 'scale=357:476,tile=3x1:padding=6:color=0xe5e3df' -frames:v 1 -q:v 2 "$dir/三图预览.jpg"
