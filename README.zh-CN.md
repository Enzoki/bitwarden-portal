# Bitwarden Portal

在 Bitwarden 和／或 Vaultwarden 密码库之间自动备份与还原。

[English](README.md) | [繁體中文](README.zh-TW.md) | [简体中文](README.zh-CN.md)

<p align="center">
  <img src="logo.png" alt=""/>
</p>

![Docker Image Version](https://img.shields.io/docker/v/reaper0x1/bitwarden-portal?label=Docker%20Image)
[![Github - Official](https://img.shields.io/badge/Github-Official-2dba4e?logo=github)](https://github.com/Reaper0x1/bitwarden-portal)

## 目录
- [项目说明](#项目说明)
- [功能](#功能)
- [Fork 说明（Enzoki）](#fork-说明enzoki)
  - [更新 Image](#更新-image)
  - [日志轮转](#日志轮转)
- [运行方式](#运行方式)
- [手动还原流程](#手动还原流程)
- [环境变量](#环境变量)
- [快速开始](#快速开始)
  - [前置条件](#前置条件)
  - [使用 .env 文件的 Docker Compose](#使用-env-文件的-docker-compose)
  - [使用环境变量的 Docker Compose](#使用环境变量的-docker-compose)
  - [本地构建](#本地构建)
- [Roadmap](#roadmap)
- [[WIP] 自签证书](#自签证书)

## 项目说明

本项目的目标是建立一套从 Bitwarden 密码库备份到自建 Vaultwarden 的流程，确保官方 Bitwarden 不可用时仍有一份副本。

这个 Docker image 会自动化 Bitwarden 密码库的**备份**与**还原**流程，提供导出、加密与备份版本管理等功能。此外，脚本也会安全地删除过旧的文件，同时保留最低数量的近期备份。

**✅ 本脚本同时适用于 Bitwarden 与 Vaultwarden**

## 功能

- **🕛 自动备份**：按 CRON 计划以 JSON 格式导出密码库数据。
- **🔒 文件加密**：使用密码加 AES-256-CBC 加密保护备份文件。
- **🧹 清理旧备份**：按可自定义的保留策略删除过旧文件。
- **🤖 自动还原**：解密并将备份导入另一个 Bitwarden 密码库。
- **📂 完整密码库管理**：还原前先删除目标中的文件夹、条目与附件。
- **😊 兼容性**：使用 Bitwarden API Key 安全访问密码库。
- **✒️ 自签证书**：支持本地域名的自签证书。
- ❌ 不支持附件备份
- **🔄 手动还原**：可手动解密并将备份导入 Bitwarden 或 Vaultwarden 密码库，以便在需要时恢复数据。
- **📝 日志输出**：每次运行除了输出到容器日志（stdout），也会写入日志文件（默认 `/app/logs/bitwarden-portal.log`，可用 `LOG_FILE` 覆盖）。

## Fork 说明（Enzoki）

本 fork 基于上游 [Reaper0x1/bitwarden-portal](https://github.com/Reaper0x1/bitwarden-portal)，新增了：

- **日志输出**（`📝`）：在 `/app/logs` 下保留日志文件，同时输出到 stdout。
- **Telegram 通知**：设置 `TELEGRAM_BOT_TOKEN` 与 `TELEGRAM_CHAT_ID` 后，成功／失败都会发送通知。
- **Tailscale sidecar**：`docker-compose.yml` 会在 portal 旁启动 `tailscale/tailscale`（`network_mode: "service:tailscale"`），让容器能访问私有网络中的目标。
- **固定 Bitwarden CLI 版本**：`Dockerfile` 通过 `BW_CLI_VERSION` build arg 固定使用 `@bitwarden/cli@2026.11.2`（Vaultwarden ≥ 1.37 需要较新的导入内容格式；旧 CLI 导入会得到 HTTP 422）。要换到更新的 CLI，在 `.env` 设置 `BW_CLI_VERSION` 即可。
- **已发布 Image**：Docker Hub 上有 `enzoki/bitwarden-portal:bw2026.11.2`（以及 `:latest`），以本仓库的 `Dockerfile` 构建。其基础 image 镜像在 `enzoki/bitwarden-portal-base:sha-a1502fa9af95`，因此重新构建不再依赖上游的 Docker Hub 仓库。

### 更新 Image

#### 例行更新（仓库代码、基础 image）

1. 若从 clone 部署，先拉取本仓库的最新变更：
   ```bash
   cd /root/composes/bitwarden-portal
   git pull
   ```
2. 重新构建 image（会同时拉取最新的基础 image）：
   ```bash
   docker compose build --pull
   ```
3. 重建容器以应用新的 image：
   ```bash
   docker compose up -d
   ```
4. 确认：
   ```bash
   docker compose ps
   docker logs --tail 20 bitwarden-portal
   ```
5. （可选）清理旧的悬空 image：
   ```bash
   docker image prune -f
   ```

#### 当 Vaultwarden 要求更新版 Bitwarden CLI

Bitwarden CLI 是刻意固定版本的：Vaultwarden 每次 release 都会在 release notes 写明 **Client compatibility**（例如 1.38.0 注明 2026.12.0+ 的新功能需要新 client，且 1.38.0 创建的帐号或升级成 V2 encryption 的帐号不能用比 2026.10.1 更旧的 client）。当固定的 CLI 太旧时，同步会失败（通常是 HTTP 422／导入错误），并触发 Telegram 失败通知。

先确认目前跑的版本与最新版：

```bash
docker exec bitwarden-portal bw --version                                     # image 内安装的版本
curl -s https://registry.npmjs.org/@bitwarden/cli/latest | jq -r .version     # npm 上的最新版
```
升级 Vaultwarden 本身之前，先看 https://github.com/dani-garcia/vaultwarden/releases 的「Client compatibility」。

要升 CLI 只需要改 `.env` 一个地方（它同时决定 build arg 和 image tag，`docker-compose.yml` 不必动）：

```bash
# 在 .env 加上或修改
BW_CLI_VERSION=2026.12.0

docker compose build --pull
docker compose up -d
docker exec bitwarden-portal bw --version      # 期望看到 2026.12.0
docker exec bitwarden-portal /app/backup.sh    # 实际跑一次同步确认成功
```

`image:` 是 `bitwarden-portal:bw${BW_CLI_VERSION:-2026.11.2}`，所以每次换 CLI 都会生成新的本地 tag，旧 image 仍在，可以回滚（`docker image prune -f` 会清掉）。

发布 image（仅维护者）：

```bash
docker tag bitwarden-portal:bw<VERSION> enzoki/bitwarden-portal:bw<VERSION>
docker tag bitwarden-portal:bw<VERSION> enzoki/bitwarden-portal:latest
docker push enzoki/bitwarden-portal:bw<VERSION>
docker push enzoki/bitwarden-portal:latest
```
同时把三份 README 的版本号与 `Dockerfile`／`docker-compose.yml` 的默认值一起更新。

如需立即执行一次同步，不必等 `CRON_SCHEDULE`：
```bash
docker exec bitwarden-portal /app/backup.sh
```

想直接用现成 image？把 `docker-compose.yml` 的 `image:` 改成 `enzoki/bitwarden-portal:latest`，执行 `docker compose pull && docker compose up -d`，不必本地构建。`:latest` 永远指向最新发布的 build；想自己控制升级时机就固定成 `:bw<VERSION>`。

### 日志轮转

脚本会追加写入 `/app/logs/bitwarden-portal.log`（由 `./logs` 挂载，本部署即 `/root/composes/bitwarden-portal/logs`）。请在主机端对它做轮转，避免占满磁盘，例如 `/etc/logrotate.d/bitwarden-portal`：

```
/root/composes/bitwarden-portal/logs/bitwarden-portal.log {
    su root root
    daily
    rotate 14
    maxsize 10M
    compress
    delaycompress
    missingok
    notifempty
    copytruncate
}
```

## 运行方式

1. **源密码库备份**
   - 以 JSON 格式导出密码库。
   - 加密导出文件。
   - 删除过旧文件并保留近期备份。

2. **目标密码库清理**
   - 导出目标密码库的现有内容。
   - 删除文件夹、条目与附件。

3. **目标密码库还原**
   - 解密最新的源密码库备份。
   - 将解密后的备份导入目标密码库。

## 手动还原流程
如需从加密的备份文件还原密码库，请按以下步骤操作：

1. **找到加密备份文件**
   确认手上有最新的加密备份文件，文件名格式应为 `<BACKUP_FILE.enc>`。

2. **解密备份**
   在终端执行以下命令解密备份：
   ```bash
   openssl enc -aes-256-cbc -d -pbkdf2 -pass «redacted-secret» -in "<BACKUP_FILE.enc>" -out "<output_file_name.json>"
   ```
   - 将 `<YOUR_ENCRYPTION_PASSWORD>` 换成加密时使用的密码。
   - 将 `<BACKUP_FILE.enc>` 换成你的加密备份文件名。
   - 将 `<output_file_name.json>` 换成解密后 JSON 文件的输出名称。

3. **导入解密后的文件**
   命令执行后，解密出的 JSON 文件会出现在当前目录，你可以将它导入 Bitwarden 或 Vaultwarden 密码库。
   **注意**：若密码库中已有相同条目，导入后会新增重复条目。

## 环境变量
脚本使用以下环境变量进行备份与还原设置：

- **脚本设置**
  - `CRON_SCHEDULE`：备份 cron 计划（默认 `0 0 * * *`，即每天 00:00）
    可用 [crontab.guru](https://crontab.guru/) 生成。

- **认证**
  - `SOURCE_ACCOUNT`：源密码库的邮箱。
  - `SOURCE_PASSWORD`：源密码库的密码。
  - `SOURCE_CLIENT_ID`：源密码库的 Client ID。
  - `SOURCE_CLIENT_SECRET`：源密码库的 Client Secret。

  - `DEST_ACCOUNT`：目标密码库的邮箱。
  - `DEST_PASSWORD`：目标密码库的密码。
  - `DEST_CLIENT_ID`：目标密码库的 Client ID。
  - `DEST_CLIENT_SECRET`：目标密码库的 Client Secret。

    获取 **Client ID** 与 **Client Secret** 的方法请见[前置条件](#前置条件)。

- **服务器设置**
  - `SOURCE_SERVER`：源密码库的 Bitwarden/Vaultwarden 服务器 URL。
  - `DEST_SERVER`：目标密码库的 Bitwarden/Vaultwarden 服务器 URL。

**注意**：源与目标可同时使用 Bitwarden 与 Vaultwarden。若自建 Vaultwarden 使用**自签证书**，请见下方[自签证书](#自签证书)一节。

- **安全参数**
  - `ENCRYPTION_PASSWORD`：加密与解密备份文件所用的密码。

- **文件管理**
  - `PUID`：设置文件权限的用户 ID。
  - `PGID`：设置文件权限的组 ID。
  - `ENABLE_PRUNING`：设为 `false` 时不修剪任何备份（默认 `true`）。
  - `RETENTION_DAYS`：超过此天数的旧文件可被删除；比此值更旧的备份会被移除。
  - `MIN_FILES`：最少保留的备份文件数量。若所有备份都超过 RETENTION_DAYS，仍会按此值保留最低数量。
  - `LOG_FILE`：日志文件路径（默认 `/app/logs/bitwarden-portal.log`）。目录不存在时会自动创建。

### 创建的目录

- **备份文件夹**
  - `backups/source`：源密码库备份的位置。
  - `backups/dest`：目标密码库备份的位置。
- **日志文件夹**
  - `logs`：日志文件输出（`logs/bitwarden-portal.log`）。请在主机端轮转（见[日志轮转](#日志轮转)），避免无限增长。

## 快速开始

### 前置条件

1. 必须已安装并配置好 **🐋 Docker**。
2. 配置源与目标密码库的访问权限（使用 API Key 认证）。
   - 获取两边的 Client ID 与 Client Secret：进入 `Account Settings` -> `Security` -> `Keys`。

### 使用 .env 文件的 Docker Compose
```yaml
services:
    bitwarden-portal:
        image: reaper0x1/bitwarden-portal:latest
        container_name: bitwarden-portal
        env_file: .env
        volumes:
            - your-backups-folder:/app/backups
        restart: unless-stopped
```
- 将 `your-backups-folder` 换成你的备份文件夹。
- 创建 `.env` 文件并设置变量（可参考 `.env.example`）。

### 使用环境变量的 Docker Compose
```yaml
services:
    bitwarden-portal:
        image: reaper0x1/bitwarden-portal:latest
        container_name: bitwarden-portal
        environment:
            # 你的 cron 计划
            - CRON_SCHEDULE=0 0 * * *
            # 你的时区
            - TZ=Europe/Berlin
            # 用于加密与解密备份文件的密码
            - ENCRYPTION_PASSWORD=strong-password
            # 源 Bitwarden/Vaultwarden 的登录信息
            - SOURCE_ACCOUNT=source@mail.com
            - SOURCE_PASSWORD=source-password
            # 这两项在 Account Settings -> Security -> Keys
            - SOURCE_CLIENT_ID=user.xxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
            - SOURCE_CLIENT_SECRET=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
            # 源服务器域名／IP
            - SOURCE_SERVER=https://vault.bitwarden.com
            # 目标 Bitwarden/Vaultwarden 的登录信息
            - DEST_ACCOUNT=dest@mail.com
            - DEST_PASSWORD=dest-password
            # 这两项在 Account Settings -> Security -> Keys
            - DEST_CLIENT_ID=user.xxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
            - DEST_CLIENT_SECRET=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
            # 目标服务器域名／IP（使用自签证书时可为 https://vaultwarden.myserver.local）
            - DEST_SERVER=http://192.168.1.10:8888
            # 运行进程与文件所属用户
            - PUID=1000
            - PGID=1000
            # 是否启用备份修剪（false/true）
            - ENABLE_PRUNING=true
            # 备份保留策略，超过此天数的备份会被删除
            - RETENTION_DAYS=30
            # 若所有备份都超过 RETENTION_DAYS，至少保留此数量
            - MIN_FILES=10
        volumes:
            - your-backups-folder:/app/backups
        restart: unless-stopped
```
- 按你的环境修改变量。
- 将 `your-backups-folder` 换成你的备份文件夹。

### 本地构建
1. Clone 仓库并进入目录：
    ```bash
    git clone https://github.com/Reaper0x1/bitwarden-portal.git && cd bitwarden-portal
    ```
2. 创建 `.env` 文件并设置变量（可参考 `.env.example`）。
3. 启动容器：
    ```bash
    docker compose up -d
    ```

## Roadmap
- 以 docker-compose 支持自签证书（不只依赖本地构建）。
- ~~输出日志。~~（已在本 fork 实现，见 [Fork 说明](#fork-说明enzoki)）
- 附件备份与转移。

## 自签证书
**[WIP]**
若你使用带自签证书的本地域名，需要把证书放进 `certs` 文件夹。

- **本地构建 image**：把 `.crt` 文件放进 `certs` 文件夹即可。
- **使用 Docker Hub image**：TO-DO
