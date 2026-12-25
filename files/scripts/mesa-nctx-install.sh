#!/usr/bin/env bash
# Replace installed mesa subpackages with the rebuilt .nctx ones.
set -euo pipefail

src=/var/tmp/mesa-nctx
srpm=$(rpm -q --qf '%{SOURCERPM}' mesa-dri-drivers)

# The rebuild may be newer than the base mesa (see ci/mesa-nctx-build.sh), so match by name.
# [0-9] after the name keeps mesa-libEGL from matching mesa-libEGL-devel.
pkgs=()
while read -r name; do
    f=$(compgen -G "$src/${name}-[0-9]*.nctx.*.x86_64.rpm" || true)
    [ -n "$f" ] || { echo "no rebuilt rpm for $name" >&2; exit 1; }
    pkgs+=("$f")
done < <(rpm -qa --qf '%{NAME} %{SOURCERPM} %{ARCH}\n' | awk -v s="$srpm" '$2 == s && $3 == "x86_64" {print $1}')

printf 'replacing: %s\n' "${pkgs[@]##*/}"
dnf -y install "${pkgs[@]}"
rm -rf "$src"
rpm -q mesa-dri-drivers mesa-vulkan-drivers
