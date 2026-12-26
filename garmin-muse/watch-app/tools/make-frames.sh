#!/usr/bin/env bash
# 영상을 화면 크기별 프레임으로 바꾼다. 사용법: tools/make-frames.sh 대기.mp4 작업중.mp4
# 영상은 5초로 가정한다. FPS를 바꾸면 MuseView.mc의 FRAME_MS와 프레임 목록도 맞춘다.
set -euo pipefail
idle=$(realpath "$1"); working=$(realpath "$2")
cd "$(dirname "$0")/.."
FPS=4
for screen in 260 416 454; do
  dir="resources-round-${screen}x${screen}/drawables"
  size=$((screen * 72 / 100))
  # AMOLED(416, 454)는 JPEG로 압축해 앱 크기를 줄인다. MIP(260)는 기본 팔레트 방식을 쓴다.
  format=""; [ "$screen" = 260 ] || format=' packingFormat="jpg"'
  rm -rf "$dir"; mkdir -p "$dir"
  ffmpeg -v error -i "$idle" -vf "fps=$FPS,scale=$size:$size" -start_number 0 -q:v 3 "$dir/idle_%02d.jpg"
  ffmpeg -v error -i "$working" -vf "fps=$FPS,scale=$size:$size" -start_number 0 -q:v 3 "$dir/working_%02d.jpg"
  {
    echo "<drawables>"
    for file in "$dir"/*.jpg; do
      name=$(basename "$file" .jpg)
      echo "  <bitmap id=\"${name^}\" filename=\"$name.jpg\"$format/>"
    done
    echo "</drawables>"
  } > "$dir/frames.xml"
done
