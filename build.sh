#!/bin/bash
#
# 构建并推送 docker 镜像（管理界面使用 zerotier-ui 预编译产物）。
# 支持通过环境变量覆盖：
#   DOCKER_IMAGE  目标镜像名，默认 muspcn/zerotier-planet
#   UI_VERSION    zerotier-ui release 版本，默认 v0.1.1（也可填 latest 或其他 tag）
#   PLATFORMS     构建平台，默认 linux/amd64（arm64 需 QEMU）
#   FORCE_BUILD   设为 1 时跳过版本比较，强制构建
#
set -e

USER=zerotier
REPO=ZeroTierOne
DOCKER_IMAGE="${DOCKER_IMAGE:-qisenm/zerotier-planet}"
UI_VERSION="${UI_VERSION:-v0.1.1}"
PLATFORMS="${PLATFORMS:-linux/amd64}"
FORCE_BUILD="${FORCE_BUILD:-0}"

latest_tag=$(curl -s "https://api.github.com/repos/$USER/$REPO/tags" | jq -r '.[].name' | grep -E "^[0-9]+\.[0-9]+\.[0-9]+$" | sort -V | tail -n 1)
latest_docker_tag=$(curl -s "https://hub.docker.com/v2/repositories/${DOCKER_IMAGE}/tags/" | jq -r '.results[].name' 2>/dev/null | grep -E "^[0-9]+\.[0-9]+\.[0-9]+$" | sort -V | tail -n 1)

if [ "$FORCE_BUILD" != "1" ] && [ -n "$latest_docker_tag" ] && [ "$latest_tag" == "$latest_docker_tag" ]; then
    echo "No new version found (docker tag already $latest_docker_tag). Set FORCE_BUILD=1 to override."
    exit 0
fi

echo "Latest ZeroTierOne tag: $latest_tag ; docker tag: ${latest_docker_tag:-<none>}"
echo "Building $DOCKER_IMAGE with zerotier-ui release: $UI_VERSION (platforms: $PLATFORMS)"
docker buildx build --platform "$PLATFORMS" \
    --build-arg UI_VERSION="$UI_VERSION" \
    -t "$DOCKER_IMAGE":latest --push .
docker buildx build --platform "$PLATFORMS" \
    --build-arg UI_VERSION="$UI_VERSION" \
    -t "${DOCKER_IMAGE}:${latest_tag}" --push .
