#!/bin/zsh
set -euo pipefail
cd "${0:a:h}/../.."
swiftc -O -module-cache-path "$PWD/build/cache" Tools/Promo/Score.swift -o build/promo/score
build/promo/score
ffmpeg -v error -y -i build/promo/video.mp4 -f f32le -ar 48000 -ac 2 -i build/promo/music.f32 -map 0:v:0 -map 1:a:0 -c:v copy -c:a aac -ar 48000 -b:a 192k -af 'loudnorm=I=-16:LRA=7:TP=-1.5' -movflags +faststart -metadata title="Memora · 让复制拥有记忆" Promo/Memora.mp4
ffmpeg -v error -y -ss 2.96 -i Promo/Memora.mp4 -frames:v 1 -q:v 1 Promo/Memora-cover.jpg
