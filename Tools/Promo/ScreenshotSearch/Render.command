#!/bin/zsh
set -euo pipefail
cd "${0:a:h}/../../.."
work=build/screen-search
src=Tools/Promo/ScreenshotSearch
dest=Launch/小红书-第四篇
mkdir -p "$work" "$dest/图文"
flags=(-swift-version 5 -module-cache-path "$PWD/build/cache")
swiftc "${flags[@]}" -O "$src/main.swift" -o "$work/movie"
"$work/movie" --art
if [[ "${1:-}" == --refresh || ! -s "$work/preview.png" || "$src/Panel.swift" -nt "$work/preview.png" ]]; then
    git archive v0.6.4 Sources | tar -x -C "$work"
    swiftc "${flags[@]}" -D PREVIEW "$work"/Sources/*.swift "$src/Panel.swift" -o "$work/panel"
    "$work/panel"
fi
"$work/movie" --slides
ffmpeg -v error -y -i "$work/card%d.png" -vf 'scale=360:480,tile=2x2:padding=5:color=white' -frames:v 1 -q:v 2 "$dest/四图预览.jpg"
[[ "${1:-}" == --slides ]] && exit 0
swiftc "${flags[@]}" -O "$src/Audio.swift" -o "$work/audio"
"$work/audio"
"$work/movie" | ffmpeg -nostdin -y -loglevel error -f rawvideo -pixel_format abgr -video_size 1080x1440 -framerate 30 -i pipe:0 -f f32le -ar 48000 -ac 2 -i "$work/sound.f32" -vf 'scale=out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p' -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -crf 15 -maxrate 9000k -bufsize 16000k -preset fast -c:a aac -b:a 192k -movflags +faststart "$dest/Memora-搜截图.mp4"
