# BlueBuild Template &nbsp; [![bluebuild build badge](https://github.com/Gicu104/wayblue-niri/actions/workflows/build.yml/badge.svg)](https://github.com/Gicu104/wayblue-niri/actions/workflows/build.yml)

See the [BlueBuild docs](https://blue-build.org/how-to/setup/) for quick setup instructions for setting up your own repository based on this template.

After setup, it is recommended you update this README to describe your custom image.

## Installation

> [!WARNING]  
> [This is an experimental feature](https://www.fedoraproject.org/wiki/Changes/OstreeNativeContainerStable), try at your own discretion.

To rebase an existing atomic Fedora installation to the latest build:

- First rebase to the unsigned image, to get the proper signing keys and policies installed:
  ```
  bootc switch ghcr.io/Gicu104/wayblue-niri:latest
  ```
- Reboot to complete the rebase:
  ```
  systemctl reboot
  ```
- Then rebase to the signed image, like so:
  ```
  bootc switch --enforce-container-sigpolicy ghcr.io/Gicu104/wayblue-niri:latest
  ```
- Reboot again to complete the installation
  ```
  systemctl reboot
  ```

The `latest` tag will automatically point to the latest build. That build will still always use the Fedora version specified in `recipe.yml`, so you won't get accidentally updated to the next major version.

## Contents

- Antigravity Tools（RPM）、Antigravity IDE 与 App（tarball，`modules/tarball-app`）。升级：改 `recipes/recipe.yml` 里的 URL / sha256。
- Fcitx5 + Rime（小鹤双拼，默认简体），Dracula 配色主题（`/usr/share/fcitx5/themes/dracula`）。
- `wl-x11-clipboard-sync`：SPICE 剪贴板与 Wayland 互通。
- Mesa 重新打包，开启 virtio-intel（`files/scripts/mesa-nctx-*.sh`）。

## ISO

If build on Fedora Atomic, you can generate an offline ISO with the instructions available [here](https://blue-build.org/how-to/generate-iso/#_top). These ISOs cannot unfortunately be distributed on GitHub for free due to large sizes, so for public projects something else has to be used for hosting.

## Verification

These images are signed with [Sigstore](https://www.sigstore.dev/)'s [cosign](https://github.com/sigstore/cosign). You can verify the signature by downloading the `cosign.pub` file from this repo and running the following command:

```bash
cosign verify --key cosign.pub ghcr.io/Gicu104/wayblue-niri
```
