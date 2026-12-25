#!/usr/bin/env bash
# Rebuild the base image's mesa SRPM with -Dintel-virtio-experimental=true into /out.
set -euo pipefail

nevr=$(rpm -q --qf '%{VERSION} %{RELEASE} %{VENDOR}\n' mesa-dri-drivers)
read -r ver rel vendor <<<"$nevr"
fedora=$(rpm -E %fedora)
dist=$(rpm -E %dist)
echo "base image mesa ${ver}-${rel} from ${vendor}"

case "$vendor" in
    negativo17.org)
        n17=https://negativo17.org/repos/multimedia/fedora-${fedora}/SRPMS
        url="${n17}/mesa-${ver}-${rel}.src.rpm"
        # negativo17 only keeps the newest SRPM. Once the base image's build is gone,
        # rebuild the newest one instead; it is never older than the base package.
        if ! curl -fsSIL --retry 3 -o /dev/null "$url"; then
            read -r ver rel < <(dnf -q repoquery --repofrompath=n17src,"$n17" --repo=n17src \
                --arch=src --latest-limit=1 --qf '%{version} %{release}\n' mesa)
            [ -n "${ver:-}" ] || { echo "no mesa SRPM in $n17" >&2; exit 1; }
            url="${n17}/mesa-${ver}-${rel}.src.rpm"
            echo "base SRPM no longer published; using newest negativo17 mesa ${ver}-${rel}"
        fi
        ;;
    "Fedora Project") url="https://kojipkgs.fedoraproject.org/packages/mesa/${ver}/${rel}/src/mesa-${ver}-${rel}.src.rpm" ;;
    *) echo "unknown mesa vendor: $vendor" >&2; exit 1 ;;
esac
srpm="mesa-${ver}-${rel}.src.rpm"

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

# Release = the SRPM's own release + .nctx, so the rebuild always sorts just above it
# (4.fc44 -> 4.nctx.fc44). %autorelease would restart at 1 and sort below.
sed -i -E "s/^Release:.*/Release:        ${rel%"$dist"}.nctx%{?dist}/" "$spec"
sed -i -E 's/^([[:space:]]*-Dintel-rt=.*\\)$/\1\n  -Dintel-virtio-experimental=true \\/' "$spec"
grep -q -- "^Release: *${rel%"$dist"}\.nctx%{?dist}$" "$spec" || { echo "Release line not patched" >&2; exit 1; }
grep -q -- '-Dintel-virtio-experimental=true' "$spec" || { echo "meson flag not added" >&2; exit 1; }

rpmbuild --define "_topdir $top" --define 'debug_package %{nil}' --nocheck \
    --target x86_64 -bb "$spec"

cp "$top"/RPMS/x86_64/*.rpm /out/
ls -l /out
