#!/bin/zsh
set -euo pipefail
cd "${0:a:h}/../../.."
work=build/prompt-flow
src=Tools/Promo/Prompts
dest=Launch/小红书-第三篇
mkdir -p "$work" "$dest"
flags=(-swift-version 5 -module-cache-path "$PWD/build/cache")
if [[ ! -f "$work/state3.png" || "$src/Panel.swift" -nt "$work/state3.png" || "$src/Prompts.swift" -nt "$work/state3.png" ]]; then
  git archive v0.6.2 Sources | tar -x -C "$work"
  swiftc "${flags[@]}" -D PREVIEW "$work"/Sources/*.swift "$src"/{Prompts,Panel}.swift -o "$work/panel"
  "$work/panel"
fi
[[ "${1:-}" == --panel ]] && exit 0
swiftc "${flags[@]}" -O "$src"/{Prompts,main}.swift -o "$work/film"
"$work/film" --proof
[[ "${1:-}" == --proof ]] && exit 0
swiftc "${flags[@]}" -O "$src/Audio.swift" -o "$work/audio"
"$work/audio"
"$work/film" | ffmpeg -nostdin -y -loglevel error -f rawvideo -pixel_format abgr -video_size 1080x1440 -framerate 30 -i pipe:0 -f f32le -ar 48000 -ac 2 -i "$work/sound.f32" -vf 'scale=out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p' -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -crf 15 -maxrate 9000k -bufsize 16000k -preset fast -c:a aac -b:a 192k -movflags +faststart "$dest/Memora-三段提示词.mp4"
cp "$work/proof00.png" "$dest/封面-三段提示词.png"
