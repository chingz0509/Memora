#!/bin/zsh
set -euo pipefail
cd "${0:a:h}/../../.."
src=Tools/Promo/CleanDesk
work=build/clean-desk
dest=Launch/小红书-第四篇/截图不堆桌面
mkdir -p "$work" "$dest"
flags=(-swift-version 5 -module-cache-path "$PWD/build/cache")
if [[ "${1:-}" == --refresh || ! -s "$work/result.txt" ]]; then
    swiftc "${flags[@]}" Tools/Promo/Rooftop/main.swift -o "$work/poster"
    mkdir -p build/rooftop
    "$work/poster" --poster
    git archive v0.6.9 Sources | tar -x -C "$work"
    swiftc -j 5 "${flags[@]}" -D PREVIEW "$work"/Sources/*.swift "$src/Panel.swift" -o "$work/panel"
    "$work/panel"
fi
swiftc "${flags[@]}" -O "$src/main.swift" -o "$work/film"
"$work/film" --check
"$work/film" --practice
cp build/rooftop/poster.png "$dest/天台放映会-演示用.png"
ffmpeg -v error -y -i "$work/frame%d.png" -vf 'scale=270:360,tile=4x3:padding=4:color=0xebe9e5' -frames:v 1 -q:v 2 "$work/grid.jpg"
[[ "${1:-}" == --check ]] && exit 0
swiftc "${flags[@]}" -O "$src/Audio.swift" -o "$work/audio"
"$work/audio"
"$work/film" | ffmpeg -nostdin -y -loglevel error -f rawvideo -pixel_format abgr -video_size 1080x1440 -framerate 30 -i pipe:0 -f f32le -ar 48000 -ac 2 -i "$work/sound.f32" -vf 'scale=out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p' -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -crf 15 -maxrate 10000k -bufsize 16000k -preset fast -af volume=2dB -c:a aac -b:a 192k -movflags +faststart "$dest/Memora-截图不堆桌面.mp4"
