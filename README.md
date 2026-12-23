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

## antigravity-manager

镜像里自带一个 rootless 的 [antigravity-manager](https://hub.docker.com/r/lbjlaq/antigravity-manager) 服务，以 neurath（UID 1000）身份运行，端口 8045。

| 文件 | 作用 |
|---|---|
| `files/system/etc/containers/systemd/users/1000/antigravity-manager.kube` | Quadlet：生成 `systemctl --user` 服务 `antigravity-manager` |
| `files/system/etc/containers/systemd/users/1000/antigravity-manager.yaml` | `podman kube play` 用的 Pod 和命名卷 `antigravity-manager-data` |
| `files/system/usr/lib/firewalld/services/antigravity-manager.xml` | firewalld 服务定义：8045/tcp |
| `files/system/usr/lib/firewalld/policies/antigravity-manager.xml` | 对所有 zone 放行该服务，不改 zone 文件 |
| `files/system/usr/lib/tmpfiles.d/linger-neurath.conf` | 等同 `loginctl enable-linger neurath` |

密钥不进镜像。rebase 并重启后，以 neurath 身份创建一次 Secret（之后的更新、重启都会保留）：

```bash
umask 077
$EDITOR /tmp/ag-secret.yaml
```
```yaml
apiVersion: v1
kind: Secret
metadata:
  name: antigravity-manager
type: Opaque
stringData:
  API_KEY: sk-...
  WEB_PASSWORD: ...
```
```bash
podman kube play /tmp/ag-secret.yaml && shred -u /tmp/ag-secret.yaml
# 开机时 Secret 还不存在，服务会反复失败直到触发启动频率限制，先清掉失败状态
systemctl --user reset-failed antigravity-manager
systemctl --user restart antigravity-manager
```

改密钥：直接再执行一次 `podman kube play`，同名 Secret 会被覆盖，然后执行 `systemctl --user restart antigravity-manager`。

## Antigravity IDE

`files/scripts/antigravity-ide.sh` 在构建时下载官方 tarball（脚本里固定了 URL 和 sha256），解压到 `/usr/lib/antigravity-ide`，并安装 `/usr/bin/antigravity-ide`、图标和 `.desktop` 文件。

升级：在 <https://antigravity.google/download/> 找到新的 Linux x64 tarball，执行 `curl -fsSLO <url> && sha256sum *.tar.gz`，把 `IDE_URL` 和 `IDE_SHA256` 改掉，提交，然后执行 `gh workflow run build.yml`。

## Antigravity App（Hub）

`files/scripts/antigravity-app.sh` 的做法和 IDE 一样：下载官方 tar.gz（固定 URL 和 sha256），解压到 `/usr/lib/antigravity-app`，安装 `/usr/bin/antigravity-app`、256px 图标（从 tarball 自带的 `icon.ico` 中提取）和 `.desktop` 文件。`.desktop` 文件注册了 `x-scheme-handler/antigravity`，用于浏览器登录后回调 App。

App 内置的自动更新改不了 `/usr`，因此不会生效。升级方式和 IDE 一样：改 `APP_URL` 和 `APP_SHA256`，然后重新云编译。

## ISO

If build on Fedora Atomic, you can generate an offline ISO with the instructions available [here](https://blue-build.org/how-to/generate-iso/#_top). These ISOs cannot unfortunately be distributed on GitHub for free due to large sizes, so for public projects something else has to be used for hosting.

## Verification

These images are signed with [Sigstore](https://www.sigstore.dev/)'s [cosign](https://github.com/sigstore/cosign). You can verify the signature by downloading the `cosign.pub` file from this repo and running the following command:

```bash
cosign verify --key cosign.pub ghcr.io/Gicu104/wayblue-niri
```
