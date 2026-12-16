FROM alpine:3.14 as builder

ENV TZ=Asia/Shanghai
ARG TAG=actions
ENV TAG=${TAG}

WORKDIR /app
ADD ./patch/entrypoint.sh /app/entrypoint.sh
ADD ./patch/http_server.js /app/http_server.js
ADD ./patch/mkworld_custom.cpp /app/patch/mkworld_custom.cpp

# init tool
RUN set -x\
    && apk update\
    && apk add --no-cache git python3 make g++ linux-headers curl pkgconfig openssl-dev jq build-base gcc cmake go \
    && echo "env prepare success!"

# make zerotier-one（保持原有逻辑）
RUN set -x\
    && curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y\
    && source "$HOME/.cargo/env"\
    && git clone https://github.com/zerotier/ZeroTierOne.git\
    && cd ZeroTierOne\
    && git checkout ${TAG}\
    && echo "切换到tag:${TAG}"\
    && make ZT_SYMLINK=1 \
    && make -j\
    && make install\
    && echo "make success!"\
    && zerotier-one -d || true\
    && sleep 5s\
    && (ps -ef |grep zerotier-one |grep -v grep |awk '{print $1}' |xargs kill -9 || true)\
    && echo "zerotier-one init success!"\
    && cd /app/ZeroTierOne/attic/world \
    && cp /app/patch/mkworld_custom.cpp .\
    && mv mkworld.cpp mkworld.cpp.bak \
    && mv mkworld_custom.cpp mkworld.cpp \
    && sh build.sh \
    && mkdir -p /var/lib/zerotier-one \
    && mv mkworld /var/lib/zerotier-one\
    && echo "mkworld build success!"

# 获取 zerotier-ui 预编译产物（由 zerotier-ui 仓库的 release.yml 构建发布）
# UI_VERSION=latest 取最新 release；默认固定为 v0.1.1，也可指定其他 tag
ARG UI_VERSION=v0.1.1
ARG UI_REPO_API=https://api.github.com/repos/Muspcn/zerotier-ui/releases
RUN set -x \
    && mkdir -p /app/zerotier-ui \
    && if [ "$UI_VERSION" = "latest" ]; then \
         ASSET_URL=$(curl -fsSL "$UI_REPO_API/latest" | jq -r '.assets[] | select(.name | endswith(".tar.gz")) | .browser_download_url' | head -n 1); \
       else \
         ASSET_URL=$(curl -fsSL "$UI_REPO_API/tags/$UI_VERSION" | jq -r '.assets[] | select(.name | endswith(".tar.gz")) | .browser_download_url' | head -n 1); \
       fi \
    && echo "UI asset: $ASSET_URL" \
    && [ -n "$ASSET_URL" ] \
    && curl -fsSL "$ASSET_URL" -o /tmp/zerotier-ui.tar.gz \
    && tar xzf /tmp/zerotier-ui.tar.gz -C /app/zerotier-ui \
    && rm -f /tmp/zerotier-ui.tar.gz \
    && echo "zerotier-ui ready"

# 运行阶段：用官方 node:20-alpine，避免 alpine 3.14 上手动装 musl-node 的兼容问题
FROM node:20-alpine

WORKDIR /app

ENV IP_ADDR4=''
ENV IP_ADDR6=''

ENV ZT_PORT=9994
ENV API_PORT=3443
ENV FILE_SERVER_PORT=3000

ENV GH_MIRROR="https://mirror.ghproxy.com/"
ENV FILE_KEY=''
ENV TZ=Asia/Shanghai

RUN set -x \
    && apk update \
    && apk add --no-cache curl jq openssl \
    && node --version \
    && mkdir -p /app/config

COPY --from=builder /app/zerotier-ui /bak/zerotier-ui
COPY --from=builder /var/lib/zerotier-one /bak/zerotier-one

# zerotier-one 在 builder(alpine 3.14 / OpenSSL 1.1) 下编译，需把 1.1 运行库带到运行阶段，
# 否则在 node:20-alpine(OpenSSL 3) 上会报 libssl.so.1.1 / libcrypto.so.1.1 symbol not found
COPY --from=builder /lib/libssl.so.1.1 /usr/lib/libssl.so.1.1
COPY --from=builder /lib/libcrypto.so.1.1 /usr/lib/libcrypto.so.1.1

COPY --from=builder /app/ZeroTierOne/zerotier-one /usr/sbin/zerotier-one
COPY --from=builder /app/entrypoint.sh /app/entrypoint.sh
COPY --from=builder /app/http_server.js /app/http_server.js

VOLUME [ "/app/dist","/app/zerotier-ui","/var/lib/zerotier-one","/app/config"]

CMD ["/bin/sh","/app/entrypoint.sh"]
