# Docker ZeroTier Planet（改造版）

基于 https://github.com/xubiaolin/docker-zerotier-planet.git 改造，改造后的仓库为 https://github.com/Muspcn/docker-zerotier-planet.git 。

> **改造内容：**管理界面由 `ztncui` 换成 [`zerotier-ui`](https://github.com/Muspcn/zerotier-ui)（直接取其 release 预编译产物，镜像内不再编译前端）；镜像改为 `qisenm/zerotier-planet:latest`，运行阶段使用 `node:20-alpine`；部署脚本的“更新”改为从 `data/zerotier/config/` 读取 IP、端口与下载密钥后重建容器。以下安装、升级和运维步骤均按改造后的脚本编写。

> **先了解：**客户端必须替换为自建 Planet 生成的 `planet` 文件才能接入；管理界面默认是 **HTTP**，部署后请立即修改默认密码。自建根节点不保证设备之间一定直连。

## 快速开始

### 1. 准备服务器

准备一台有**公网 IPv4 地址**的 Linux 服务器，安装 Docker 和 Git。部署脚本面向 Linux；镜像构建脚本默认 `linux/amd64`。尚未安装 Docker 时，可参考 [Docker 官方安装文档](https://docs.docker.com/engine/install/)。

在服务器防火墙和云平台安全组中放行实际使用的端口（安装时可按提示修改默认值）：

| 默认端口 | 协议 | 用途 |
| --- | --- | --- |
| `9994` | TCP、UDP | ZeroTier 通信 |
| `3443` | TCP | Web 管理界面，默认是 **HTTP**，不是 HTTPS |
| `3000` | TCP | `planet` / `moon` 文件下载服务；仅在需要远程下载时对外开放 |

> 不建议将管理界面或文件下载入口直接暴露给不受信任的访问者。下载链接中的密钥应当按凭据保管。

### 2. 运行部署脚本

```bash
git clone https://github.com/Muspcn/docker-zerotier-planet.git
cd docker-zerotier-planet
./deploy.sh
```

菜单选项：`1. 安装`、`2. 卸载`、`3. 更新`、`4. 查看信息`、`5. 重置密码`、`6. CentOS 内核升级`、`7. 检查是否设置代理`、`0. 退出`。

选择 **1. 安装**，脚本会先删除当前项目目录下的 `data/zerotier/`（有 10 秒倒计时），然后依次询问 ZeroTier 端口、管理界面端口、文件下载端口，并选择自动获取或手动填写服务器公网 IP / IPv6。脚本会使用 `lsof` 检查端口占用，必要时自动安装该工具，并拉取 `qisenm/zerotier-planet:latest` 镜像创建容器 `myztplanet`。

**已有部署不要直接选“安装”：该流程会清空 `data/zerotier/`。升级请选“更新”，操作前仍建议先备份。**

请在项目目录运行脚本：数据路径按当前工作目录计算。部署后可检查容器和日志：

```bash
docker ps --filter name=myztplanet
docker logs myztplanet
```

### 3. 创建网络并下载文件

1. 打开 `http://<服务器公网 IP>:3443`（若修改了管理端口，请使用实际端口）并登录。**默认用户名为 `admin`，默认密码为 `password`；首次登录后立即修改密码。**
2. 在 **Networks** 页面点击 **Add Network**，填写名称并创建网络，记下生成的 **Network ID**。需要自动分配虚拟 IP 时，在网络设置中使用 **Easy Setup** 配置地址段。
3. 从部署完成时脚本打印的下载地址获取 `planet` 文件，也可以直接从服务器的 `./data/zerotier/dist/` 复制。分发给需要连接此私有 Planet 的客户端。`moon` 文件同样生成在该目录中，本节点自身已配置为 moon，其他节点按需下载使用。

安装结束时脚本会打印类似下面的信息，其中 `key` 来自 `data/zerotier/config/file_server.key`：

```
moon配置和planet配置在 .../data/zerotier/dist 目录下
moons 文件下载： http://<公网IP>:3000/<moon文件名>?key=<下载密钥>
planet文件下载： http://<公网IP>:3000/planet?key=<下载密钥>
```

> **请备份整个 `data/zerotier/` 目录。**其中不仅有供客户端下载的文件，还包含节点身份、签名密钥、控制器、管理界面数据，以及下载密钥和端口配置。不要将该目录或下载密钥提交到公开仓库。

### 这套部署包含什么

| 组件 | 作用 |
| --- | --- |
| Planet | ZeroTier 根节点，帮助客户端发现网络；客户端需使用本项目生成的 `planet` 文件 |
| Moon | 部署时会把本节点同时配置为 moon，并在 `dist` 目录生成 `.moon` 文件，供其他节点按需使用 |
| Controller / Web 管理界面 | 创建网络、授权成员并管理地址分配；界面为 `zerotier-ui` |
| 文件下载服务 | 提供生成文件的下载入口；下载链接必须带 `key` 参数 |

ZeroTier 会尝试让节点直接通信；是否能够直连仍取决于双方网络、NAT 和防火墙环境。自建 Planet 不能替代端到端连通性排查。

## 客户端接入

**通用流程：**在客户端安装 ZeroTier → 备份原有 `planet`（如果存在）→ 放入服务器生成的新文件 → 重启 ZeroTier 服务 → 加入创建的 Network ID → 在管理界面授权设备 → 检查分配地址和连接状态。

下面命令中的 `0123456789abcdef` 仅作为 **Network ID 示例**，执行时请替换为自己创建的 ID。不同发行版或客户端版本的安装路径可能不同，请以实际安装位置为准。

### Windows

1. 安装 [ZeroTier One 客户端](https://www.zerotier.com/download/)，将生成的 `planet` 放到 `C:\ProgramData\ZeroTier\One\planet`（`ProgramData` 默认隐藏）；覆盖前备份原文件。
2. 在 Windows“服务”中重启 **ZeroTier One**，再在可调用 `zerotier-cli.bat` 的管理员终端加入网络：

   ```powershell
   zerotier-cli.bat join 0123456789abcdef
   zerotier-cli.bat peers
   ```

3. 在管理界面的成员列表中勾选该设备的 **Authorized**，确认它获得虚拟 IP。`peers` 输出中可查看 Planet 和其他节点的连接状态；**Planet 为 DIRECT 不代表所有设备之间也都直连**。

![Windows 服务管理](assets/restart_service.png)

### Linux

将 `planet` 备份并复制到 ZeroTier 数据目录（通常是 `/var/lib/zerotier-one/planet`），重启服务，然后加入网络：

```bash
sudo cp planet /var/lib/zerotier-one/planet
sudo systemctl restart zerotier-one
sudo zerotier-cli join 0123456789abcdef
sudo zerotier-cli peers
```

覆盖前请先备份目标路径已有的文件；如果系统没有使用 systemd，请使用该系统对应的服务管理命令。最后回到管理界面授权该设备。

### macOS

将 `planet` 备份并放入 `/Library/Application Support/ZeroTier/One/`，重启 ZeroTier One 后加入网络，并在管理界面授权。路径中包含空格；使用终端操作时需要正确引用路径。服务重启方式以当前安装版本为准。

### OpenWrt

先确认所安装的 ZeroTier 插件是否支持自定义 `planet`，以及它实际使用的数据目录。部分插件使用 `/etc/config/zero/planet`；放入文件后在 OpenWrt 管理界面重启 ZeroTier，再加入网络并授权设备。**不要在未核实目录的情况下直接创建或覆盖系统软链接。**

### Android 与 iOS

- **Android：**可参考支持自定义 Planet 的第三方客户端 [ZerotierFix](https://github.com/kaaass/ZerotierFix)，使用前请自行检查其版本兼容性及维护状态。
- **iOS：**替换 `planet` 需要客户端或系统提供相应能力；可了解 [ZeroTieriOSFix](https://github.com/lemon4ex/ZeroTieriOSFix) 等非官方方案，其适用条件和风险由使用者自行评估。**WireGuard 是另一种协议，不能直接作为 ZeroTier 客户端加入本项目创建的网络。**

## 运维与安全

### 数据目录与备份

部署脚本将以下宿主机目录挂载进容器；备份时应保留整个 `data/zerotier/`，而不只是 `planet` 文件：

| 宿主机路径 | 用途 |
| --- | --- |
| `data/zerotier/dist/` | 导出的 `planet` / `moon` 文件 |
| `data/zerotier/zerotier-ui/` | `zerotier-ui` 程序、`.env`（含 ZeroTier token）与登录数据 |
| `data/zerotier/one/` | ZeroTier 身份与控制器数据 |
| `data/zerotier/config/` | 公网 IP、各端口配置和 `file_server.key` 下载密钥 |

选择菜单 **3. 更新** 会拉取最新镜像、删除旧容器，再用 `config/` 中保存的 IP、端口和下载密钥重建容器，挂载的数据卷保持不变；更新前仍建议手动备份。选择“安装”会清空 `data/zerotier/`，不是无损升级。数据目录非空时容器不会重新生成 `planet` / `moon`：**只改环境变量或配置文件里的端口、IP，不会更新已生成的节点信息和客户端文件。**

需要查看当前访问地址、端口和下载链接时，在项目目录运行 `./deploy.sh` 并选择 **4. 查看信息**。

### 保护管理界面和下载入口

- 首次登录立即修改默认密码；管理界面默认使用 `http://`，`3443` 只是端口号，**不表示已启用 TLS**。
- 使用防火墙限制管理端口的访问来源；对外提供管理界面时，建议由 Nginx 等反向代理终止 HTTPS。
- 下载链接必须带 `key` 参数，不要公开传播。密钥写入 `data/zerotier/config/file_server.key`。文件服务读取 `SECRET_KEY` 环境变量；**若未显式固定该值，容器每次启动都会生成新密钥并覆盖该文件，旧下载链接随之失效。**部署脚本安装时未传入 `SECRET_KEY`，如需固定链接请使用下面的手动运行方式并显式指定。

以下示例假设 Nginx 与容器运行在同一台主机，证书已自行准备，且 `3443` 是实际映射的管理端口。还应通过防火墙限制对 `3443` 的直接公网访问：

```nginx
server {
    listen 80;
    server_name planet.example.com;
    return 301 https://$host$request_uri;
}

server {
    listen 443 ssl;
    server_name planet.example.com;

    ssl_certificate /path/to/fullchain.pem;
    ssl_certificate_key /path/to/privkey.pem;
    ssl_protocols TLSv1.2 TLSv1.3;

    location / {
        proxy_pass http://127.0.0.1:3443;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
```

### 手动运行容器（不使用部署脚本）

仓库没有附带 Compose 文件。如果需要固定下载密钥或自行编排，可先创建数据目录，再执行下面的命令；端口和 IP 按实际情况替换，`SECRET_KEY` 用 `openssl rand -hex 16` 之类的方式生成长随机值：

```bash
mkdir -p data/zerotier/{dist,zerotier-ui,one,config}

docker run -d --name myztplanet \
  -p 9994:9994 -p 9994:9994/udp -p 3443:3443 -p 3000:3000 \
  -e IP_ADDR4=<服务器公网IPv4> -e IP_ADDR6='' \
  -e ZT_PORT=9994 -e API_PORT=3443 -e FILE_SERVER_PORT=3000 \
  -e SECRET_KEY=<长随机字符串> \
  -v ./data/zerotier/dist:/app/dist \
  -v ./data/zerotier/zerotier-ui:/app/zerotier-ui \
  -v ./data/zerotier/one:/var/lib/zerotier-one \
  -v ./data/zerotier/config:/app/config \
  --restart unless-stopped \
  qisenm/zerotier-planet:latest
```

> 修改监听端口时，请同步修改环境变量、端口映射和防火墙规则。**不要把填有真实公网 IP、下载密钥或私密配置的命令记录提交到公开仓库。**手动方式不提供 `deploy.sh` 的交互流程，遇到问题请检查 `docker logs myztplanet`。

### 卸载

在项目目录运行 `./deploy.sh`，选择 **2. 卸载**：脚本会停止并删除容器、删除镜像，然后询问是否删除数据目录。若手动管理容器，可执行 `docker rm -f myztplanet`；**这只删除容器，不等于清除宿主机的 `data/zerotier/` 数据**。删除数据前请先核实目录内容并完成备份。

## 常见问题

### 为什么无法连接自建 Planet？

先核对客户端是否使用**当前部署生成的** `planet` 并已重启 ZeroTier；再检查服务器公网 IP，以及 `9994/tcp`、`9994/udp` 的容器端口映射、服务器防火墙和云平台安全组。自定义过端口时，以实际配置为准。

### 已加入网络，为什么仍 ping 不通其他设备？

确认两端都已加入**同一个 Network ID**、在管理界面获得授权并分配了地址；随后检查目标设备操作系统防火墙是否允许 ICMP 和所需业务端口。不能仅凭 `join OK` 判断网络已经可用。

### 如何判断直连还是中转？

在客户端运行 `zerotier-cli peers`，查看目标节点对应的连接状态。`DIRECT` 表示该条连接直连，`RELAY` 表示该条连接经中转；连接到 Planet 为 `DIRECT` 并不保证到其他 LEAF 也直连。

### 为什么看不到 ZeroTier 官方 Planet？

客户端替换为本项目生成的 `planet` 后，根节点列表指向自建 Planet，不会同时显示官方 Planet。请确认使用该文件是你的预期操作。

### 服务器公网 IP 或通信端口变了怎么办？

备份整个 `data/zerotier/` 后重新规划部署，并生成与新地址相符的 `planet` 文件，然后重新分发给客户端。已有数据非空时，**仅重启容器或改环境变量不会重生成文件**；重新安装会删除旧数据和身份，操作前务必备份。

### 忘记管理密码怎么办？

在项目目录运行 `./deploy.sh`，选择 **5. 重置密码**。脚本会把 `data/zerotier/zerotier-ui/etc/default.passwd` 覆盖为 `passwd` 并重启容器，密码恢复为默认值 `password`；登录后立即更换。不要为重置密码删除 `data/zerotier/`，其中还保存着节点和网络数据。

### 支持自定义端口和 ARM 服务器吗？

管理界面可以通过域名与反向代理访问；Planet 生成逻辑使用 `IP_ADDR4` / `IP_ADDR6` 填写节点地址，不能简单用域名替代 IP。安装脚本可自定义 ZeroTier、管理和下载三个端口，改端口后记得同步放行防火墙。镜像构建脚本 `build.sh` 默认构建 `linux/amd64`，构建 ARM 镜像需设置 `PLATFORMS=linux/arm64` 并准备好 QEMU；拉取前请确认镜像包含对应架构。

### PVE LXC 容器内没有创建虚拟网卡怎么办？

ZeroTier 需要访问 TUN 设备。请按当前 Proxmox / LXC 版本核对容器的 TUN 设备映射、权限和网络配置；修改特权模式或放宽设备权限会改变安全边界，不建议在不了解影响时直接套用旧版配置片段。

## 风险声明

本项目用于学习和研究。自行部署需要维护服务器、凭据和客户端配置；请评估安全与可用性风险，并遵守适用的法律及服务条款。项目维护者不对使用本项目产生的损失承担责任。
