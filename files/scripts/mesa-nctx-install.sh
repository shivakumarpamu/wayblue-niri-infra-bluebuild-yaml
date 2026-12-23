#!/usr/bin/env bash
# Replace installed mesa subpackages with the rebuilt .nctx ones.
set -euo pipefail

src=/var/tmp/mesa-nctx
ver_rel=$(rpm -q --qf '%{VERSION}-%{RELEASE}' mesa-dri-drivers)
srpm=$(rpm -q --qf '%{SOURCERPM}' mesa-dri-drivers)

pkgs=()
while read -r name; do
    f=$(compgen -G "$src/${name}-${ver_rel%.*}.nctx.*.x86_64.rpm" || true)
    [ -n "$f" ] || { echo "no rebuilt rpm for $name ($ver_rel)" >&2; exit 1; }
    pkgs+=("$f")
done < <(rpm -qa --qf '%{NAME} %{SOURCERPM} %{ARCH}\n' | awk -v s="$srpm" '$2 == s && $3 == "x86_64" {print $1}')

printf 'replacing: %s\n' "${pkgs[@]##*/}"
dnf -y install "${pkgs[@]}"
rm -rf "$src"
rpm -q mesa-dri-drivers mesa-vulkan-drivers
