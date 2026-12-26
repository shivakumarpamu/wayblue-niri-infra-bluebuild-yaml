#!/usr/bin/env bash
# GitHub 仓库删掉后同名重建，跑一次这个：
#   1. 签名私钥写回 secret SIGNING_SECRET（secret 不随 git push 过去）
#   2. 删掉还绑在旧仓库上的 ghcr 包（新仓库的 workflow 写不进去，改授权没有 API）
#   3. 触发构建，检查镜像公开、签名能用 cosign.pub 验证
# 用法：ci/repo-recreated.sh [--force]    --force：已绑定当前仓库的包也删
# 私钥来源可用 KEY_CMD 覆盖；私钥有密码时设 COSIGN_PASSWORD。
set -euo pipefail
cd "$(dirname "$0")/.."

force=0
[[ ${1-} == --force ]] && force=1

COSIGN=(cosign)
command -v cosign >/dev/null || COSIGN=(nix run nixpkgs#cosign --)
export COSIGN_PASSWORD=${COSIGN_PASSWORD-}

scopes=$(gh api -i user 2>/dev/null | tr -d '\r' | sed -n 's/^[Xx]-[Oo][Aa]uth-[Ss]copes: //p') || true
for s in repo workflow read:packages delete:packages; do
  if [[ ", $scopes," != *", $s,"* ]]; then
    echo "gh token 无效或缺少 $s，先运行：gh auth login -h github.com -s read:packages,delete:packages" >&2
    exit 1
  fi
done

repo=$(gh repo view --json nameWithOwner -q .nameWithOwner)
owner=${repo%%/*}
image=$(sed -n 's/^name: *//p' recipes/recipe.yml)
packages=(mesa-nctx "$image")
echo "仓库 $repo，镜像 ghcr.io/${owner,,}/$image"

# 1. 签名私钥
key=$(bash -c "${KEY_CMD:-pass show bluebuild/wayblue-niri/cosign.key}")
if ! diff -q <("${COSIGN[@]}" public-key --key <(printf '%s\n' "$key")) cosign.pub >/dev/null; then
  echo "私钥和 cosign.pub 不是一对，停止" >&2
  exit 1
fi
printf '%s\n' "$key" | gh secret set SIGNING_SECRET -R "$repo"
unset key
echo "SIGNING_SECRET 已写入"

# 2. 包：没绑定到当前仓库（按仓库 id 比，不按名字）就删
repo_id=$(gh api "repos/$repo" -q .id)
for p in "${packages[@]}"; do
  if ! linked=$(gh api "/user/packages/container/$p" -q '.repository.id // ""' 2>/dev/null); then
    echo "$p：不存在，构建时新建"
    continue
  fi
  if [[ $linked == "$repo_id" && $force == 0 ]]; then
    echo "$p：已绑定当前仓库，保留"
    continue
  fi
  n=$(gh api --paginate "/user/packages/container/$p/versions" -q '.[].id' | wc -l)
  read -rp "$p：绑定的仓库 id=${linked:-无}，当前是 $repo_id。删除整个包（$n 个版本，30 天内可恢复）？[y/N] " a
  if [[ $a != [yY] ]]; then
    echo "跳过 $p"
    continue
  fi
  gh api -X DELETE "/user/packages/container/$p"
  echo "$p：已删除"
done

# 3. 构建并检查
since=$(date -u -d '-1 min' +%FT%TZ)
gh workflow run build.yml -R "$repo"
run=
for _ in {1..30}; do
  run=$(gh run list -R "$repo" -w build.yml -e workflow_dispatch -L 5 --json databaseId,createdAt \
    -q "map(select(.createdAt >= \"$since\")) | first | .databaseId // \"\"")
  [[ -n $run ]] && break
  sleep 2
done
[[ -n $run ]] || { echo "找不到刚触发的构建" >&2; exit 1; }
gh run watch "$run" -R "$repo" --exit-status

vis=$(gh api "/user/packages/container/$image" -q .visibility)
echo "$image 可见性：$vis"
[[ $vis == public ]] || echo "→ 来宾要匿名拉取：https://github.com/users/$owner/packages/container/$image/settings 底部 Danger Zone 改成 Public（没有 API）"
"${COSIGN[@]}" verify --key cosign.pub "ghcr.io/${owner,,}/$image:latest" >/dev/null && echo SIGNED-OK
