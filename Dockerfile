FROM alpine:3.14 as builder

ENV TZ=Asia/Shanghai
ARG TAG=actions
ENV TAG=${TAG}

WORKDIR /app
ADD ./patch/entrypoint.sh /app/entrypoint.sh
ADD ./patch/http_server.js /app/http_server.js
ADD ./patch/mkworld_custom.cpp /app/patch/mkworld_custom.cpp

# init tool（xz 用于解包 Node）
RUN set -x\
    && apk update\
    && apk add --no-cache git python3 npm make g++ linux-headers curl pkgconfig openssl-dev jq build-base gcc cmake go xz \
    && echo "env prepare success!"

# Node 20 (musl)：前端构建与生产服务器需要（fetch / AbortSignal.timeout）
ARG NODE_VERSION=v20.19.0
RUN set -x \
    && curl -fsSL "https://nodejs.org/dist/${NODE_VERSION}/node-${NODE_VERSION}-linux-x64-musl.tar.xz" -o /tmp/node.tar.xz \
    && tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 \
    && rm -f /tmp/node.tar.xz \
    && node --version && npm --version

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

# make zerotier-ui（替换原 ztncui；不再需要 argon2 原生编译）
ARG UI_REPO=https://github.com/Muspcn/zerotier-ui.git
ARG UI_REF=main
RUN set -x \
    && git clone --depth 1 -b ${UI_REF} ${UI_REPO} /app/zerotier-ui \
    && cd /app/zerotier-ui \
    && npm install --no-audit --no-fund \
    && npm run build \
    && echo "ui frontend built" \
    && rm -rf node_modules \
    && cd server \
    && npm install --omit=dev --no-audit --no-fund \
    && echo "ui server deps installed"

FROM alpine:3.14

WORKDIR /app

ENV IP_ADDR4=''
ENV IP_ADDR6=''

ENV ZT_PORT=9994
ENV API_PORT=3443
ENV FILE_SERVER_PORT=3000

ENV GH_MIRROR="https://mirror.ghproxy.com/"
ENV FILE_KEY=''
ENV TZ=Asia/Shanghai

# 运行阶段同样需要 Node 20
ARG NODE_VERSION=v20.19.0
RUN set -x \
    && apk update \
    && apk add --no-cache curl jq openssl xz \
    && curl -fsSL "https://nodejs.org/dist/${NODE_VERSION}/node-${NODE_VERSION}-linux-x64-musl.tar.xz" -o /tmp/node.tar.xz \
    && tar -xJf /tmp/node.tar.xz -C /usr/local --strip-components=1 \
    && rm -f /tmp/node.tar.xz \
    && node --version \
    && mkdir -p /app/config

COPY --from=builder /app/zerotier-ui /bak/zerotier-ui
COPY --from=builder /var/lib/zerotier-one /bak/zerotier-one

COPY --from=builder /app/ZeroTierOne/zerotier-one /usr/sbin/zerotier-one
COPY --from=builder /app/entrypoint.sh /app/entrypoint.sh
COPY --from=builder /app/http_server.js /app/http_server.js

VOLUME [ "/app/dist","/app/zerotier-ui","/var/lib/zerotier-one","/app/config"]

CMD ["/bin/sh","/app/entrypoint.sh"]
