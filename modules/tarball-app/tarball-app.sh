#!/usr/bin/env bash
# 本地 BlueBuild 模块：把固定版本的上游 tarball 装进镜像。相当于 Nix 的 fetchurl + installPhase，
# 版本、哈希等输入都写在 recipe.yml 里，这里只负责执行。配置以 JSON 形式作为 $1 传入。
#
# 每个 app 的字段：
#   name              必填，安装到 /usr/lib/<name>，并创建 /usr/bin/<name>
#   url, sha256       必填，tarball 地址和 sha256
#   bin               必填，启动程序在 tarball 内的相对路径（去掉顶层目录之后）
#   args              可选，启动时固定追加的参数列表。有它时 /usr/bin/<name> 是一个 exec 包装脚本，否则是符号链接
#   icon, icon-size   可选，.png 或 .ico 的相对路径和像素尺寸，装到 hicolor/<size>x<size>/apps/<name>.png
#   ldd-check         可选，需要用 ldd 检查依赖是否齐全的 ELF 文件相对路径列表
#   strip-components  可选，默认 1（上游 tarball 都带一层顶层目录）
# .desktop 文件是静态的，放在 files/system/usr/share/applications/ 由 files 模块带入。
set -euo pipefail

mapfile -t apps < <(jq -c '.apps[]' <<<"$1")
[ "${#apps[@]}" -gt 0 ] || { echo "tarball-app: no apps configured" >&2; exit 1; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

for app in "${apps[@]}"; do
  get() { jq -r --arg k "$1" '.[$k] // empty' <<<"$app"; }
  name=$(get name) url=$(get url) sha256=$(get sha256) bin=$(get bin)
  icon=$(get icon) icon_size=$(get icon-size)
  strip=$(get strip-components); strip=${strip:-1}
  for v in name url sha256 bin; do
    [ -n "${!v}" ] || { echo "tarball-app: '$v' missing in $app" >&2; exit 1; }
  done

  # 不用 /opt：ostree 上它指向可写的 /var/opt，不属于镜像
  prefix=/usr/lib/$name
  echo "tarball-app: $name <- $url"

  curl -fsSL --retry 3 -o "$tmp/$name.tar.gz" "$url"
  echo "$sha256  $tmp/$name.tar.gz" | sha256sum -c -

  mkdir -p "$prefix"
  tar -xzf "$tmp/$name.tar.gz" -C "$prefix" --strip-components="$strip" --no-same-owner
  rm -f "$tmp/$name.tar.gz"
  chown -R root:root "$prefix"
  # 去掉所有 setuid/setgid（Electron 的 chrome-sandbox）。内核允许非特权 user namespace 时
  # Chromium 优先用它做沙箱；官方 .deb 的 postinst 在这种情况下也设成 0755
  find "$prefix" -type f -perm /6000 -exec chmod ug-s {} +

  [ -x "$prefix/$bin" ] || { echo "tarball-app: $prefix/$bin is not executable" >&2; exit 1; }
  mapfile -t args < <(jq -r '.args[]? // empty' <<<"$app")
  if [ "${#args[@]}" -gt 0 ]; then
    rm -f "/usr/bin/$name"
    printf '#!/bin/sh\nexec %q %s "$@"\n' "$prefix/$bin" "$(printf '%q ' "${args[@]}")" >"/usr/bin/$name"
    chmod 0755 "/usr/bin/$name"
  else
    ln -sf "$prefix/$bin" "/usr/bin/$name"
  fi

  if [ -n "$icon" ]; then
    [ -n "$icon_size" ] || { echo "tarball-app: icon-size required with icon for $name" >&2; exit 1; }
    # .png 直接复制；.ico 取出指定尺寸的那一帧（该帧需以 PNG 存储，256px 帧通常如此）
    python3 - "$prefix/$icon" "$icon_size" \
      "/usr/share/icons/hicolor/${icon_size}x${icon_size}/apps/$name.png" <<'EOF'
import os, struct, sys
src, size, dst = sys.argv[1], int(sys.argv[2]), sys.argv[3]
data = open(src, "rb").read()
PNG = b"\x89PNG\r\n\x1a\n"
if src.endswith(".ico"):
    (count,) = struct.unpack_from("<H", data, 4)
    for i in range(count):
        w, h, _, _, _, _, n, off = struct.unpack_from("<BBBBHHII", data, 6 + 16 * i)
        if (w or 256) == size and (h or 256) == size and data[off:off + 8] == PNG:
            data = data[off:off + n]
            break
    else:
        sys.exit(f"no {size}x{size} PNG frame in {src}")
elif not data.startswith(PNG):
    sys.exit(f"{src} is not a PNG")
w, h = struct.unpack(">II", data[16:24])
if (w, h) != (size, size):
    sys.exit(f"{src} is {w}x{h}, icon-size says {size}")
os.makedirs(os.path.dirname(dst), exist_ok=True)
open(dst, "wb").write(data)
EOF
  fi

  # 构建以 root 运行，Electron 应用拒绝以 root 启动，所以只检查动态链接
  mapfile -t elfs < <(jq -r '."ldd-check"[]? // empty' <<<"$app")
  for f in "${elfs[@]}"; do
    if ldd "$prefix/$f" | grep 'not found'; then
      echo "tarball-app: missing libraries for $prefix/$f" >&2
      exit 1
    fi
  done

  echo "tarball-app: $name installed to $prefix"
done
