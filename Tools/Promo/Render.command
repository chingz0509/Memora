#!/bin/zsh
set -euo pipefail
cd "${0:a:h}/../.."
mkdir -p Promo build/promo
target=(-module-cache-path "$PWD/build/cache" -swift-version 5 -target arm64-apple-macosx14.0)
swiftc "${target[@]}" Sources/Brand.swift Tools/Icon.swift -o build/icon
build/icon --promo
if [[ "${1:-}" != "--reuse" ]]; then
    swiftc "${target[@]}" -D PREVIEW Sources/*.swift Tools/Promo/Stills.swift -o build/promo/stills
    build/promo/stills
fi
swiftc "${target[@]}" -O Tools/Promo/Film.swift -o build/promo/film
build/promo/film --proof
build/promo/film | ffmpeg -nostdin -y -loglevel error -f rawvideo -pixel_format abgr -video_size 1080x1350 -framerate 30 -i pipe:0 -vf 'scale=out_color_matrix=bt709:flags=accurate_rnd+full_chroma_int,format=yuv420p' -colorspace bt709 -color_primaries bt709 -color_trc bt709 -c:v libx264 -crf 16 -maxrate 6000k -bufsize 9500k -preset fast -an build/promo/video.mp4
zsh Tools/Promo/Mix.command
