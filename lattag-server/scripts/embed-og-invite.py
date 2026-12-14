#!/usr/bin/env python3
"""固定の og:image(/og/invite.jpg)を アプリが 書き出した JPEG に おきかえる(v164)。
使い方:アプリの Debug「シェアカード」(-debugExportShareCards YES)で 書き出した friend_fixed.jpg を わたす
  python3 scripts/embed-og-invite.py <friend_fixed.jpg>      → src/og_invite.ts を 書きなおす
1200×630・JPEG・400KB 以下 だけ うけつける。(前の make-og-invite.py は 使わない・のこしてある)"""
import base64, struct, sys, os
src = sys.argv[1]
b = open(src, "rb").read()
assert b[:2] == b"\xff\xd8", "JPEG では ありません"
assert len(b) <= 400 * 1024, "400KB を こえています"
i = 2; w = h = 0
while i + 9 < len(b):
    assert b[i] == 0xFF
    m = b[i + 1]
    if 0xC0 <= m <= 0xCF and m not in (0xC4, 0xC8, 0xCC):
        h, w = struct.unpack(">HH", b[i + 5:i + 9]); break
    i += 2 + struct.unpack(">H", b[i + 2:i + 4])[0]
assert (w, h) == (1200, 630), f"大きさが ちがいます {w}x{h}"
out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src", "og_invite.ts")
open(out, "w").write("// 自動生成(scripts/embed-og-invite.py)。招待ページの 固定の og:image(1200×630 JPEG・アプリの「ロック画面」名前なし版)。直接 編集しない\nexport const OG_INVITE_JPEG_BASE64 =\n  \"" + base64.b64encode(b).decode() + "\";\n")
print("ok", len(b), "bytes")
