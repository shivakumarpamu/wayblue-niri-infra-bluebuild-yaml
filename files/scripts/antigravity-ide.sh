#!/usr/bin/env bash
# 构建期安装 Antigravity IDE（官方只给 Linux tar.gz，没有维护中的 RPM 仓库）。
# 升级：从 https://antigravity.google/download/ 取新的 linux-x64 tarball 地址，
# 下载后 sha256sum，改下面两行，提交并重新云编译。
set -euo pipefail

IDE_URL='https://edgedl.me.gvt1.com/edgedl/release2/j0qc3/antigravity/stable/2.10.0-5643617398816768/linux-x64/Antigravity%20IDE.tar.gz'
IDE_SHA256='f95d60362a342e7a19186825b4dde57d5031eb9d1c820519a967ed2fc824d09d'

PREFIX=/usr/lib/antigravity-ide # 不用 /opt：ostree 上它指向可写的 /var/opt，不属于镜像
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl -fsSL --retry 3 -o "$tmp/ide.tar.gz" "$IDE_URL"
echo "$IDE_SHA256  $tmp/ide.tar.gz" | sha256sum -c -

mkdir -p "$PREFIX"
tar -xzf "$tmp/ide.tar.gz" -C "$PREFIX" --strip-components=1 --no-same-owner
chown -R root:root "$PREFIX"
# tarball 里 chrome-sandbox 带 setuid root。wayblue 允许非特权 user namespace，
# Chromium 会优先用它做沙箱，所以去掉 setuid，少一个 root 权限的二进制。
chmod 0755 "$PREFIX/chrome-sandbox"

# 启动脚本是 VS Code 的 bin/antigravity-ide，通过符号链接调用时会 readlink 回安装目录
ln -sf "$PREFIX/bin/antigravity-ide" /usr/bin/antigravity-ide

install -Dm0644 "$PREFIX/resources/app/resources/linux/code.png" \
  /usr/share/icons/hicolor/1024x1024/apps/antigravity-ide.png

# 文件名与 package.json 的 desktopName 一致，Wayland 下窗口才能匹配到图标
cat >/usr/share/applications/antigravity-ide.desktop <<'EOF'
[Desktop Entry]
Name=Antigravity IDE
Comment=Google Antigravity IDE
GenericName=Text Editor
Exec=/usr/bin/antigravity-ide %F
Icon=antigravity-ide
Type=Application
StartupNotify=false
StartupWMClass=Antigravity IDE
Categories=TextEditor;Development;IDE;
MimeType=text/plain;inode/directory;
Actions=new-empty-window;
Keywords=antigravity;vscode;

[Desktop Action new-empty-window]
Name=New Empty Window
Exec=/usr/bin/antigravity-ide --new-window %F
Icon=antigravity-ide

EOF

cat >/usr/share/applications/antigravity-ide-url-handler.desktop <<'EOF'
[Desktop Entry]
Name=Antigravity IDE - URL Handler
Exec=/usr/bin/antigravity-ide --open-url %U
Icon=antigravity-ide
Type=Application
NoDisplay=true
StartupNotify=true
Categories=Utility;TextEditor;Development;IDE;
MimeType=x-scheme-handler/antigravity-ide;
Keywords=antigravity;vscode;
EOF

# 冒烟检查。构建以 root 运行，bin/antigravity-ide 会拒绝 root，所以绕过它直接调 CLI
ELECTRON_RUN_AS_NODE=1 "$PREFIX/antigravity-ide" "$PREFIX/resources/app/out/cli.js" --version
