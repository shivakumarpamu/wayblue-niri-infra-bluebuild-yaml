#!/usr/bin/env bash
# Rebuild the base image's mesa SRPM with -Dintel-virtio-experimental=true into /out.
set -euo pipefail

nevr=$(rpm -q --qf '%{VERSION} %{RELEASE} %{VENDOR}\n' mesa-dri-drivers)
read -r ver rel vendor <<<"$nevr"
fedora=$(rpm -E %fedora)
srpm="mesa-${ver}-${rel}.src.rpm"

case "$vendor" in
    negativo17.org) url="https://negativo17.org/repos/multimedia/fedora-${fedora}/SRPMS/${srpm}" ;;
    "Fedora Project") url="https://kojipkgs.fedoraproject.org/packages/mesa/${ver}/${rel}/src/${srpm}" ;;
    *) echo "unknown mesa vendor: $vendor" >&2; exit 1 ;;
esac
echo "mesa ${ver}-${rel} from ${vendor}"

work=/tmp/mesa-nctx
mkdir -p "$work" /out
cd "$work"
curl -fsSL --retry 5 -o "$srpm" "$url"
rpm -K --nosignature "$srpm"

repo=()
if [ "$vendor" = negativo17.org ]; then
    if dnf repolist --all 2>/dev/null | grep -q '^fedora-multimedia '; then
        repo=(--enablerepo=fedora-multimedia)
    else
        curl -fsSL -o /etc/yum.repos.d/negativo17-multimedia.repo https://negativo17.org/repos/fedora-multimedia.repo
    fi
fi
dnf -y "${repo[@]}" install rpm-build
dnf -y "${repo[@]}" builddep "$srpm"

top="$work/rpmbuild"
rpm --define "_topdir $top" -i "$srpm"
spec="$top/SPECS/mesa.spec"

sed -i -E 's/^(Release:[[:space:]]+%autorelease)[[:space:]]*$/\1 -e nctx/' "$spec"
sed -i -E 's/^([[:space:]]*-Dintel-rt=.*\\)$/\1\n  -Dintel-virtio-experimental=true \\/' "$spec"
grep -q -- '-e nctx' "$spec" || { echo "Release line not patched" >&2; exit 1; }
grep -q -- '-Dintel-virtio-experimental=true' "$spec" || { echo "meson flag not added" >&2; exit 1; }

rpmbuild --define "_topdir $top" --define 'debug_package %{nil}' --nocheck \
    --target x86_64 -bb "$spec"

cp "$top"/RPMS/x86_64/*.rpm /out/
ls -l /out
