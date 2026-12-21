#!/bin/zsh
set -euo pipefail
unsetopt BG_NICE
cd "${0:a:h}/../../.."
work=build/send-shot
src=Tools/Promo/SendShot
base=Launch/小红书-第四篇/截图发微信
mkdir -p "$work/wallpaper"
if [[ ! -s "$work/toast.txt" || ! -s "$work/folder.png" ]]; then
    "$src/Render.command" --check
fi
swiftc -O -swift-version 5 -module-cache-path "$PWD/build/cache" "$src/main.swift" -o "$work/film"
swiftc -O -swift-version 5 -module-cache-path "$PWD/build/cache" "$src/Audio.swift" -o "$work/audio"
"$work/audio"
render_desktop_variant() {
    local theme=$1 title=$2
    local target="$base/$title"
    mkdir -p "$target"
    export MEMORA_DESK="$theme" MEMORA_OUTPUT="$target/"
    "$work/film" --cover
    "$work/film" | ffmpeg -nostdin -y -loglevel error -f rawvideo -pixel_format abgr -video_size 1080x1440 -framerate 30 -i pipe:0 -f f32le -ar 48000 -ac 2 -i "$work/sound.f32" -vf 'scale=out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p' -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -threads 3 -crf 15 -maxrate 10000k -bufsize 16000k -preset veryfast -af volume=2dB -c:a aac -b:a 192k -movflags +faststart "$target/Memora-截图发微信-$title.mp4"
    echo "Finished $title"
}
render_desktop_variant linen 米白 & a=$!
render_desktop_variant mist 雾蓝 & b=$!
render_desktop_variant coast 海湾 & c=$!
wait "$a";wait "$b";wait "$c"
