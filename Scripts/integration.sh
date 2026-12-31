#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build
fixture=$(mktemp -d "$PWD/.build/fixture.XXXXXX")
trap 'if [[ -n "${server:-}" ]]; then kill "$server" 2>/dev/null || true; wait "$server" 2>/dev/null || true; fi; rm -rf "$fixture"' EXIT
ffmpeg -loglevel error -f lavfi -i color=c=0x2e918f:size=640x360:rate=24 -f lavfi -i anullsrc=channel_layout=stereo:sample_rate=44100 -t 5 -c:a aac -c:v libx264 -g 24 -pix_fmt yuv420p -f hls -hls_time 1 -hls_playlist_type vod "$fixture/second.m3u8"
cat > "$fixture/first.m3u" <<'EOF2'
#EXTM3U
#EXTINF:-1 group-title="分组 A",测试 1
second.m3u8?stream=1
#EXTINF:-1 group-title="分组 B",测试 2
second.m3u8?stream=2
EOF2
cp "$fixture/first.m3u" "$fixture/mislabeled.html"
printf '<html>\nhttps://example.org/unrelated.m3u8\n</html>\n' > "$fixture/webpage.html"
python3 -u - "$fixture" >"$fixture/port" 2>"$fixture/server.log" <<'PY' &
import http.server, os, sys
os.chdir(sys.argv[1])
http.server.SimpleHTTPRequestHandler.extensions_map.update({'.ts': 'video/mp2t', '.m3u8':'application/vnd.apple.mpegurl'})
server=http.server.ThreadingHTTPServer(("127.0.0.1",0),http.server.SimpleHTTPRequestHandler)
print(server.server_port)
server.serve_forever()
PY
server=$!
swiftc -parse-as-library -D INTEGRATION -j 6 Core/*.swift App/{Store,Storage,Design,Share,ChannelStill,Player}.swift Scripts/Integration.swift -o .build/Integration
.build/Integration "http://127.0.0.1:$(cat "$fixture/port")/" "$fixture"
