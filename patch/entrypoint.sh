#!/bin/sh

set -x 

# 配置路径和端口
ZEROTIER_PATH="/var/lib/zerotier-one"
APP_PATH="/app"
CONFIG_PATH="${APP_PATH}/config"
BACKUP_PATH="/bak"
UI_PATH="${APP_PATH}/zerotier-ui"
UI_BACKUP_PATH="${BACKUP_PATH}/zerotier-ui"

# 启动 ZeroTier、文件服务与 zerotier-ui
function start() {
    echo "Start zerotier and zerotier-ui"
    cd $ZEROTIER_PATH && ./zerotier-one -p$(cat ${CONFIG_PATH}/zerotier-one.port) -d || exit 1
    nohup node ${APP_PATH}/http_server.js &> ${APP_PATH}/server.log & 
    cd $UI_PATH && exec node server/production.mjs
}

# 检查文件服务器端口配置文件
function check_file_server() {
    if [ ! -f "${CONFIG_PATH}/file_server.port" ]; then
        echo "file_server.port does not exist, generating it"
        echo "${FILE_SERVER_PORT}" > ${CONFIG_PATH}/file_server.port
    else
        echo "file_server.port exists, reading it"
        FILE_SERVER_PORT=$(cat ${CONFIG_PATH}/file_server.port)
    fi
    echo "${FILE_SERVER_PORT}"
}

# 初始化 ZeroTier 数据
function init_zerotier_data() {
    echo "Initializing ZeroTier data"
    echo "${ZT_PORT}" > ${CONFIG_PATH}/zerotier-one.port
    cp -r ${BACKUP_PATH}/zerotier-one/* $ZEROTIER_PATH

    cd $ZEROTIER_PATH
    openssl rand -hex 16 > authtoken.secret
    ./zerotier-idtool generate identity.secret identity.public
    ./zerotier-idtool initmoon identity.public > moon.json

    IP_ADDR4=${IP_ADDR4:-$(curl -s https://ipv4.icanhazip.com/)}
    IP_ADDR6=${IP_ADDR6:-$(curl -s https://ipv6.icanhazip.com/)}

    echo "IP_ADDR4=$IP_ADDR4"
    echo "IP_ADDR6=$IP_ADDR6"
    ZT_PORT=$(cat ${CONFIG_PATH}/zerotier-one.port)
    echo "ZT_PORT=$ZT_PORT"

    if [ -n "$IP_ADDR4" ] && [ -n "$IP_ADDR6" ]; then
        stableEndpoints="[\"$IP_ADDR4/${ZT_PORT}\",\"$IP_ADDR6/${ZT_PORT}\"]"
    elif [ -n "$IP_ADDR4" ]; then
        stableEndpoints="[\"$IP_ADDR4/${ZT_PORT}\"]"
    elif [ -n "$IP_ADDR6" ]; then
        stableEndpoints="[\"$IP_ADDR6/${ZT_PORT}\"]"
    else
        echo "IP_ADDR4 and IP_ADDR6 are both empty!"
        exit 1
    fi

    echo "$IP_ADDR4" > ${CONFIG_PATH}/ip_addr4
    echo "$IP_ADDR6" > ${CONFIG_PATH}/ip_addr6
    echo "stableEndpoints=$stableEndpoints"

    jq --argjson newEndpoints "$stableEndpoints" '.roots[0].stableEndpoints = $newEndpoints' moon.json > temp.json && mv temp.json moon.json
    ./zerotier-idtool genmoon moon.json && mkdir -p moons.d && cp ./*.moon ./moons.d

    ./mkworld
    if [ $? -ne 0 ]; then
        echo "mkmoonworld failed!"
        exit 1
    fi

    mkdir -p ${APP_PATH}/dist/
    mv world.bin ${APP_PATH}/dist/planet
    cp *.moon ${APP_PATH}/dist/
    echo "mkmoonworld success!"
}

# 检查并初始化 ZeroTier
function check_zerotier() {
    mkdir -p $ZEROTIER_PATH
    if [ "$(ls -A $ZEROTIER_PATH)" ]; then
        echo "$ZEROTIER_PATH is not empty, starting directly"
    else
        init_zerotier_data
    fi
}

# 初始化 zerotier-ui 数据（对齐 ztncui 的 etc/passwd 与 .env）
function init_ui_data() {
    echo "Initializing zerotier-ui data"
    cp -r ${UI_BACKUP_PATH}/* $UI_PATH/

    echo "Configuring zerotier-ui"
    mkdir -p ${CONFIG_PATH}
    echo "${API_PORT}" > ${CONFIG_PATH}/ztncui.port

    # 账号文件：从 default.passwd 播种（argon2，与 ztncui 默认账号一致）
    mkdir -p ${UI_PATH}/etc
    if [ ! -f "${UI_PATH}/etc/passwd" ]; then
        cp -v ${UI_PATH}/etc/default.passwd ${UI_PATH}/etc/passwd
    fi

    TOKEN=$(cat ${ZEROTIER_PATH}/authtoken.secret)
    cat > ${UI_PATH}/.env <<EOF
HTTP_PORT=${API_PORT}
HTTP_ALL_INTERFACES=true
NODE_ENV=production
ZT_ADDR=localhost:${ZT_PORT}
ZT_TOKEN=${TOKEN}
ZTUI_PLANET_DIR=/app/dist
EOF
    chmod 600 ${UI_PATH}/.env
    echo "zerotier-ui configuration successful!"
}

# 让 UI 后端知道 planet / moon 所在目录；兼容已有卷（旧 .env 缺该变量时补写）
ensure_planet_dir_env() {
    if [ ! -f "${UI_PATH}/.env" ]; then
        return
    fi
    if ! grep -q '^ZTUI_PLANET_DIR=' "${UI_PATH}/.env"; then
        echo "ZTUI_PLANET_DIR=/app/dist" >> "${UI_PATH}/.env"
        echo "Added ZTUI_PLANET_DIR to ${UI_PATH}/.env"
    fi
}

# 检查并初始化 zerotier-ui
function check_ui() {
    mkdir -p $UI_PATH
    if [ "$(ls -A $UI_PATH)" ]; then
        echo "${API_PORT}" > ${CONFIG_PATH}/ztncui.port
        # 兼容旧卷：已有程序但缺 .env 时补写
        if [ ! -f "${UI_PATH}/.env" ]; then
            TOKEN=$(cat ${ZEROTIER_PATH}/authtoken.secret)
            cat > ${UI_PATH}/.env <<EOF
HTTP_PORT=${API_PORT}
HTTP_ALL_INTERFACES=true
NODE_ENV=production
ZT_ADDR=localhost:${ZT_PORT}
ZT_TOKEN=${TOKEN}
EOF
            chmod 600 ${UI_PATH}/.env
        fi
        ensure_planet_dir_env
        echo "$UI_PATH is not empty, starting directly"
    else
        init_ui_data
    fi
}

check_file_server
check_zerotier
check_ui
ensure_planet_dir_env
start
