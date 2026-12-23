#!/usr/bin/env bash
# 构建期安装 Antigravity App（Hub）。用官方 "Standalone archives" 的 tar.gz，固定版本。
# 升级：从 https://antigravity.google/download/ 取新的 Linux x64 .tar.gz 地址，
# 下载后 sha256sum，改下面两行，提交并重新云编译。
set -euo pipefail

APP_URL='https://storage.googleapis.com/antigravity-public/antigravity-hub/2.43.0-5263520628080640/linux-x64/Antigravity.tar.gz'
APP_SHA256='33bbb3033bc1eb97157d122200b7a6bfdf0b5fc50e0e55c5a3eca4b197f3b1f6'

PREFIX=/usr/lib/antigravity-app # 不用 /opt：ostree 上它指向可写的 /var/opt，不属于镜像
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL --retry 3 -o "$tmp/app.tar.gz" "$APP_URL"
echo "$APP_SHA256  $tmp/app.tar.gz" | sha256sum -c -

mkdir -p "$PREFIX"
tar -xzf "$tmp/app.tar.gz" -C "$PREFIX" --strip-components=1 --no-same-owner
chown -R root:root "$PREFIX"
# 官方 .deb 的 postinst 在内核支持 user namespace 时同样设为 0755（不带 setuid）
chmod 0755 "$PREFIX/chrome-sandbox"

ln -sf "$PREFIX/antigravity-app" /usr/bin/antigravity-app

# tarball 不带 PNG 图标，从 icon.ico 里取出 256x256 那一帧（ICO 里存的就是完整 PNG）
python3 - "$PREFIX/resources/app.asar.unpacked/icon.ico" \
  /usr/share/icons/hicolor/256x256/apps/antigravity-app.png <<'EOF'
import os, struct, sys
data = open(sys.argv[1], "rb").read()
(count,) = struct.unpack_from("<H", data, 4)
for i in range(count):
    w, h, _, _, _, _, size, off = struct.unpack_from("<BBBBHHII", data, 6 + 16 * i)
    png = data[off:off + size]
    if w == 0 and h == 0 and png.startswith(b"\x89PNG\r\n\x1a\n"):
        os.makedirs(os.path.dirname(sys.argv[2]), exist_ok=True)
        open(sys.argv[2], "wb").write(png)
        break
else:
    sys.exit("no 256x256 PNG frame in icon.ico")
EOF

# 与官方 .deb 里的 antigravity-app.desktop 一致，只把 Exec 换成本镜像的路径。
# x-scheme-handler/antigravity 是浏览器登录完成后回调 App 用的
cat >/usr/share/applications/antigravity-app.desktop <<'EOF'
[Desktop Entry]
Name=Antigravity App
Exec=/usr/bin/antigravity-app %U
Terminal=false
Type=Application
Icon=antigravity-app
StartupWMClass=antigravity-app
GenericName=Agentic Desktop Application
Comment=Antigravity - Agentic Desktop Application
MimeType=x-scheme-handler/antigravity;
Categories=Development;
EOF

# 冒烟检查：不启动 GUI（构建以 root 运行），只确认主程序和 language_server 能被动态链接
ldd "$PREFIX/antigravity-app" "$PREFIX/resources/bin/language_server" | (! grep 'not found')
echo "Antigravity App installed, Electron $(cat "$PREFIX/version")" # version 文件里是 Electron 版本，不是 App 版本
