#!/usr/bin/env bash
# XrayR 镜像构建脚本
#
# 用法（在源码目录里跑）:
#   ./build.sh                                  # 只构建本机架构，存本地
#   PLATFORMS=linux/amd64 ./build.sh            # 出 amd64（美国机器用），存本地
#   PUSH=1 IMAGE=registry.cn-hangzhou.aliyuncs.com/ns/xrayr-node:0.9.6 ./build.sh
#   PLATFORMS=linux/amd64,linux/arm64 PUSH=1 IMAGE=<仓库>/xrayr-node:0.9.6 ./build.sh
#
# 可选环境变量:
#   IMAGE       镜像名:tag            默认 xrayr-node:0.9.6
#   PLATFORMS   目标平台              默认 linux/arm64（本机架构）
#   PUSH        1=推到仓库            默认 0
#   GOPROXY     Go 模块代理           默认 https://goproxy.cn,direct
#   DOCKERFILE  使用的 Dockerfile     默认 Dockerfile（国内拉不动 golang 镜像时用 Dockerfile.mirror）
#   BUILDER     buildx builder 名称    默认 multi
set -euo pipefail
cd "$(dirname "$0")"

IMAGE="${IMAGE:-xrayr-node:0.9.6}"
PLATFORMS="${PLATFORMS:-linux/arm64}"
PUSH="${PUSH:-0}"
GOPROXY="${GOPROXY:-https://goproxy.cn,direct}"
DOCKERFILE="${DOCKERFILE:-Dockerfile}"
BUILDER="${BUILDER:-multi}"

echo "==> 镜像      : $IMAGE"
echo "==> 平台      : $PLATFORMS"
echo "==> Dockerfile: $DOCKERFILE"
echo "==> GOPROXY   : $GOPROXY"

if [ ! -f "$DOCKERFILE" ]; then
  echo "!! 找不到 $DOCKERFILE"; exit 1
fi

if [[ "$PLATFORMS" == *,* ]] && [ "$PUSH" != "1" ]; then
  echo "!! 多平台构建必须 PUSH=1：本地 docker 存不下多架构 manifest，只能直接推仓库"
  exit 1
fi

# buildx + docker-container driver（多平台必需；单平台也用它，行为一致）
if ! docker buildx inspect "$BUILDER" >/dev/null 2>&1; then
  echo "==> 创建 buildx builder: $BUILDER"
  docker buildx create --name "$BUILDER" --driver docker-container >/dev/null
fi
docker buildx use "$BUILDER" >/dev/null

ARGS=(build
      --platform "$PLATFORMS"
      -f "$DOCKERFILE"
      -t "$IMAGE"
      --build-arg "GOPROXY=$GOPROXY"
      --progress=plain)

if [ "$PUSH" = "1" ]; then
  ARGS+=(--push)
else
  ARGS+=(--load)
fi
ARGS+=(.)

echo "==> 开始构建（首次要下 Go 工具链 + 约 2GB 模块，耐心等）"
docker "${ARGS[@]}"

echo "==> 完成"
docker images | grep -E "$(echo "$IMAGE" | sed 's/:.*//')" || true

cat <<'TIP'

下一步:
  本地起一下看看能不能跑:
    docker run --rm <镜像> version
    docker run --rm -v /etc/XrayR/config.yml:/etc/XrayR/config.yml:ro \
      <镜像> config check -c /etc/XrayR/config.yml

  生产部署:
    docker pull <镜像>
    docker run -d --name xrayr --restart=unless-stopped \
      -v /etc/XrayR/config.yml:/etc/XrayR/config.yml:ro \
      -p 443:443 <镜像>
TIP
