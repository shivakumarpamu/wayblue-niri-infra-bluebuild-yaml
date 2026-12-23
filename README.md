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

## Antigravity Tools（antigravity-manager 桌面版）

`recipes/recipe.yml` 的 `dnf` 模块按 URL 安装官方 release 里的 RPM，启动命令是 `antigravity-tools`，数据目录是 `~/.antigravity_tools`。用桌面版是因为切换账号时它会直接写入本机 Antigravity App 和 IDE 的登录状态（`state.vscdb` 和系统密钥环）。Docker 版只能做 API 网关，碰不到本机客户端。

升级：改 URL 里的版本号，提交，然后执行 `gh workflow run build.yml`。manager 自带的更新写不了只读的 `/usr`，不会生效。

请在 VM 的图形桌面里使用（Virtual Machine Manager）。桌面登录时 gnome-keyring 会解锁，manager 重启 App 或 IDE 时窗口也会出现在同一个桌面上。niri 没有系统托盘，所以托盘图标不显示，但不影响主窗口。

## Antigravity IDE 与 App（Hub）

两者上游都只提供 tarball。`recipes/recipe.yml` 里的 `tarball-app` 模块声明了每个应用的 `url`、`sha256`、启动程序和图标。执行逻辑在本地模块 `modules/tarball-app/tarball-app.sh`：下载、校验、解压到 `/usr/lib/<name>`，创建 `/usr/bin/<name>`，安装 hicolor 图标，去掉 `chrome-sandbox` 的 setuid，用 `ldd` 检查依赖。`.desktop` 文件是静态文件，放在 `files/system/usr/share/applications/`。App 的 `.desktop` 注册了 `x-scheme-handler/antigravity`，用于浏览器登录后回调。

升级：在 <https://antigravity.google/download/> 找到新的 Linux x64 tar.gz，执行 `curl -fsSLO <url> && sha256sum *.tar.gz`，改 recipe 里对应的 `url` 和 `sha256`，提交，然后执行 `gh workflow run build.yml`。App 内置的自动更新写不了只读的 `/usr`，不会生效。

再加一个只有 tarball 的应用：在 `apps:` 下加一项，再在 `files/system/usr/share/applications/` 放一个 `<name>.desktop`。

## ISO

If build on Fedora Atomic, you can generate an offline ISO with the instructions available [here](https://blue-build.org/how-to/generate-iso/#_top). These ISOs cannot unfortunately be distributed on GitHub for free due to large sizes, so for public projects something else has to be used for hosting.

## Verification

These images are signed with [Sigstore](https://www.sigstore.dev/)'s [cosign](https://github.com/sigstore/cosign). You can verify the signature by downloading the `cosign.pub` file from this repo and running the following command:

```bash
cosign verify --key cosign.pub ghcr.io/Gicu104/wayblue-niri
```
