#!/usr/bin/env bash
# Install pinned upstream tarballs. Per app: name, url, sha256, bin (required);
# args, icon, icon-size, ldd-check, strip-components (optional, default 1).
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

  prefix=/usr/lib/$name
  echo "tarball-app: $name <- $url"

  curl -fsSL --retry 3 -o "$tmp/$name.tar.gz" "$url"
  echo "$sha256  $tmp/$name.tar.gz" | sha256sum -c -

  mkdir -p "$prefix"
  tar -xzf "$tmp/$name.tar.gz" -C "$prefix" --strip-components="$strip" --no-same-owner
  rm -f "$tmp/$name.tar.gz"
  chown -R root:root "$prefix"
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

  mapfile -t elfs < <(jq -r '."ldd-check"[]? // empty' <<<"$app")
  for f in "${elfs[@]}"; do
    if ldd "$prefix/$f" | grep 'not found'; then
      echo "tarball-app: missing libraries for $prefix/$f" >&2
      exit 1
    fi
  done

  echo "tarball-app: $name installed to $prefix"
done
