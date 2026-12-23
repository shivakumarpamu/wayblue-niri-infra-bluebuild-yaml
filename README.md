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
