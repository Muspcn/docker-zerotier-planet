#!/bin/bash
#
# 构建并推送 docker 镜像（管理界面使用 zerotier-ui）。
# 支持通过环境变量覆盖：
#   DOCKER_IMAGE  目标镜像名，默认 muspcn/zerotier-planet
#   UI_REPO       zerotier-ui 仓库地址，默认 https://github.com/Muspcn/zerotier-ui.git
#   UI_REF        zerotier-ui 分支/标签，默认 main
#   FORCE_BUILD   设为 1 时跳过版本比较，强制构建
#
set -e

USER=zerotier
REPO=ZeroTierOne
DOCKER_IMAGE="${DOCKER_IMAGE:-muspcn/zerotier-planet}"
UI_REPO="${UI_REPO:-https://github.com/Muspcn/zerotier-ui.git}"
UI_REF="${UI_REF:-main}"
FORCE_BUILD="${FORCE_BUILD:-0}"

latest_tag=$(curl -s "https://api.github.com/repos/$USER/$REPO/tags" | jq -r '.[].name' | grep -E "^[0-9]+\.[0-9]+\.[0-9]+$" | sort -V | tail -n 1)
latest_docker_tag=$(curl -s "https://hub.docker.com/v2/repositories/${DOCKER_IMAGE}/tags/" | jq -r '.results[].name' 2>/dev/null | grep -E "^[0-9]+\.[0-9]+\.[0-9]+$" | sort -V | tail -n 1)

if [ "$FORCE_BUILD" != "1" ] && [ -n "$latest_docker_tag" ] && [ "$latest_tag" == "$latest_docker_tag" ]; then
    echo "No new version found (docker tag already $latest_docker_tag). Set FORCE_BUILD=1 to override."
    exit 0
fi

echo "Latest ZeroTierOne tag: $latest_tag ; docker tag: ${latest_docker_tag:-<none>}"
echo "Building $DOCKER_IMAGE with UI: $UI_REPO@$UI_REF"
docker buildx build --platform linux/arm64,linux/amd64 \
    --build-arg UI_REPO="$UI_REPO" \
    --build-arg UI_REF="$UI_REF" \
    -t "$DOCKER_IMAGE":latest --push .
docker buildx build --platform linux/arm64,linux/amd64 \
    --build-arg UI_REPO="$UI_REPO" \
    --build-arg UI_REF="$UI_REF" \
    -t "${DOCKER_IMAGE}:${latest_tag}" --push .
