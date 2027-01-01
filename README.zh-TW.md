# Bitwarden Portal

自動化 Bitwarden 與／或 Vaultwarden 密碼庫之間的備份與還原。

[English](README.md) | [繁體中文](README.zh-TW.md) | [简体中文](README.zh-CN.md)

<p align="center">
  <img src="logo.png" alt=""/>
</p>

![Docker Image Version](https://img.shields.io/docker/v/reaper0x1/bitwarden-portal?label=Docker%20Image)
[![Github - Official](https://img.shields.io/badge/Github-Official-2dba4e?logo=github)](https://github.com/Reaper0x1/bitwarden-portal)

## 目錄
- [專案說明](#專案說明)
- [功能](#功能)
- [Fork 說明（Enzoki）](#fork-說明enzoki)
  - [更新 Image](#更新-image)
  - [Log 輪替](#log-輪替)
- [運作方式](#運作方式)
- [手動還原流程](#手動還原流程)
- [環境變數](#環境變數)
- [快速開始](#快速開始)
  - [前置條件](#前置條件)
  - [使用 .env 檔案的 Docker Compose](#使用-env-檔案的-docker-compose)
  - [使用環境變數的 Docker Compose](#使用環境變數的-docker-compose)
  - [本機建置](#本機建置)
- [Roadmap](#roadmap)
- [[WIP] 自簽憑證](#自簽憑證)

## 專案說明

本專案的目標是建立一套從 Bitwarden 密碼庫備份到自架 Vaultwarden 的流程，確保官方 Bitwarden 無法使用時仍然保有一份副本。

這個 Docker image 會自動化 Bitwarden 密碼庫的**備份**與**還原**流程，提供匯出、加密與備份版本管理等功能。此外，腳本也會安全地刪除過舊的檔案，同時保留最低數量的近期備份。

**✅ 本腳本同時適用於 Bitwarden 與 Vaultwarden**

## 功能

- **🕛 自動備份**：依 CRON 排程以 JSON 格式匯出密碼庫資料。
- **🔒 檔案加密**：以密碼搭配 AES-256-CBC 加密來保護備份檔。
- **🧹 清除舊備份**：依可自訂的保留策略刪除過舊檔案。
- **🤖 自動還原**：解密並匯入備份到另一個 Bitwarden 密碼庫。
- **📂 完整密碼庫管理**：還原前先刪除目的地中的資料夾、項目與附件。
- **😊 相容性**：使用 Bitwarden API Key 安全存取密碼庫。
- **✒️ 自簽憑證**：支援本地網域的自簽憑證。
- ❌ 不支援附件備份
- **🔄 手動還原**：可手動解密並匯入備份到 Bitwarden 或 Vaultwarden 密碼庫，以便在需要時復原資料。
- **📝 日誌輸出**：每次執行除了輸出到容器日誌（stdout），也會寫入日誌檔（預設 `/app/logs/bitwarden-portal.log`，可用 `LOG_FILE` 覆寫）。

## Fork 說明（Enzoki）

本 fork 建立於上游 [Reaper0x1/bitwarden-portal](https://github.com/Reaper0x1/bitwarden-portal)，新增了：

- **日誌輸出**（`📝`）：在 `/app/logs` 下保留日誌檔，同時輸出到 stdout。
- **Telegram 通知**：設定 `TELEGRAM_BOT_TOKEN` 與 `TELEGRAM_CHAT_ID` 後，成功／失敗都會發送通知。
- **Tailscale sidecar**：`docker-compose.yml` 會在 portal 旁啟動 `tailscale/tailscale`（`network_mode: "service:tailscale"`），讓容器能連到私人網路中的目的地。
- **固定 Bitwarden CLI 版本**：`Dockerfile` 透過 `BW_CLI_VERSION` build arg 固定使用 `@bitwarden/cli@2026.11.2`（Vaultwarden ≥ 1.37 需要較新的匯入內容格式；舊 CLI 匯入會得到 HTTP 422）。要換到更新的 CLI，在 `.env` 設定 `BW_CLI_VERSION` 即可。
- **已發布 Image**：Docker Hub 上有 `enzoki/bitwarden-portal:bw2026.11.2`（以及 `:latest`），以本 repo 的 `Dockerfile` 建置。其基礎 image 鏡像在 `enzoki/bitwarden-portal-base:sha-a1502fa9af95`，因此重新建置不再依賴上游的 Docker Hub repo。

### 更新 Image

#### 例行更新（repo 程式碼、基礎 image）

1. 若是從 clone 部署，先拉取本 repo 的最新變更：
   ```bash
   cd /root/composes/bitwarden-portal
   git pull
   ```
2. 重新建置 image（會一併拉取最新的基礎 image）：
   ```bash
   docker compose build --pull
   ```
3. 重建容器以套用新的 image：
   ```bash
   docker compose up -d
   ```
4. 確認：
   ```bash
   docker compose ps
   docker logs --tail 20 bitwarden-portal
   ```
5. （選用）清除舊的懸空 image：
   ```bash
   docker image prune -f
   ```

#### 當 Vaultwarden 要求更新版 Bitwarden CLI

Bitwarden CLI 是刻意固定版本的：Vaultwarden 每次 release 都會在 release notes 寫明 **Client compatibility**（例如 1.38.0 註明 2026.12.0+ 的新功能需要新 client，且 1.38.0 建立的帳號或升級成 V2 encryption 的帳號不能用比 2026.10.1 更舊的 client）。當固定的 CLI 太舊時，同步會失敗（通常是 HTTP 422／匯入錯誤），並觸發 Telegram 失敗通知。

先確認目前跑的版本與最新版：

```bash
docker exec bitwarden-portal bw --version                                     # image 內安裝的版本
curl -s https://registry.npmjs.org/@bitwarden/cli/latest | jq -r .version     # npm 上的最新版
```
升級 Vaultwarden 本身之前，先看 https://github.com/dani-garcia/vaultwarden/releases 的「Client compatibility」。

要升 CLI 只需要改 `.env` 一個地方（它同時決定 build arg 和 image tag，`docker-compose.yml` 不必動）：

```bash
# 在 .env 加上或修改
BW_CLI_VERSION=2026.12.0

docker compose build --pull
docker compose up -d
docker exec bitwarden-portal bw --version      # 期望看到 2026.12.0
docker exec bitwarden-portal /app/backup.sh    # 實際跑一次同步確認成功
```

`image:` 是 `bitwarden-portal:bw${BW_CLI_VERSION:-2026.11.2}`，所以每次換 CLI 都會產生新的本機 tag，舊 image 仍在，可以回滾（`docker image prune -f` 會清掉）。

發布 image（僅維護者）：

```bash
docker tag bitwarden-portal:bw<VERSION> enzoki/bitwarden-portal:bw<VERSION>
docker tag bitwarden-portal:bw<VERSION> enzoki/bitwarden-portal:latest
docker push enzoki/bitwarden-portal:bw<VERSION>
docker push enzoki/bitwarden-portal:latest
```
同時把三份 README 的版本號與 `Dockerfile`／`docker-compose.yml` 的預設值一起更新。

若要立即執行一次同步，不必等 `CRON_SCHEDULE`：
```bash
docker exec bitwarden-portal /app/backup.sh
```

想直接用現成 image？把 `docker-compose.yml` 的 `image:` 改成 `enzoki/bitwarden-portal:latest`，執行 `docker compose pull && docker compose up -d`，不必本機建置。`:latest` 永遠指向最新發布的 build；想自己控制升級時機就固定成 `:bw<VERSION>`。

### Log 輪替

腳本會附加寫入 `/app/logs/bitwarden-portal.log`（由 `./logs` 掛載，本部署即 `/root/composes/bitwarden-portal/logs`）。請在主機端對它做輪替，避免佔滿磁碟，例如 `/etc/logrotate.d/bitwarden-portal`：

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

## 運作方式

1. **來源密碼庫備份**
   - 以 JSON 格式匯出密碼庫。
   - 加密匯出檔。
   - 刪除過舊檔案並保留近期備份。

2. **目的地密碼庫清理**
   - 匯出目的地密碼庫的現有內容。
   - 刪除資料夾、項目與附件。

3. **目的地密碼庫還原**
   - 解密最新的來源密碼庫備份。
   - 將解密後的備份匯入目的地密碼庫。

## 手動還原流程
若要從加密的備份檔還原密碼庫，請依照以下步驟：

1. **找到加密備份檔**
   確認你手上有最新的加密備份檔，檔名格式應為 `<BACKUP_FILE.enc>`。

2. **解密備份**
   在終端機執行以下指令來解密備份：
   ```bash
   openssl enc -aes-256-cbc -d -pbkdf2 -pass «redacted-secret» -in "<BACKUP_FILE.enc>" -out "<output_file_name.json>"
   ```
   - 將 `<YOUR_ENCRYPTION_PASSWORD>` 換成加密時使用的密碼。
   - 將 `<BACKUP_FILE.enc>` 換成你的加密備份檔名稱。
   - 將 `<output_file_name.json>` 換成解密後 JSON 檔的輸出名稱。

3. **匯入解密後的檔案**
   指令執行後，解密出的 JSON 檔會出現在目前目錄，你可以將它匯入 Bitwarden 或 Vaultwarden 密碼庫。
   **注意**：若密碼庫中已有相同項目，匯入後會新增重複項目。

## 環境變數
腳本使用以下環境變數進行備份與還原設定：

- **腳本設定**
  - `CRON_SCHEDULE`：備份 cron 排程（預設 `0 0 * * *`，即每天 00:00）
    可用 [crontab.guru](https://crontab.guru/) 產生。

- **認證**
  - `SOURCE_ACCOUNT`：來源密碼庫的電子郵件。
  - `SOURCE_PASSWORD`：來源密碼庫的密碼。
  - `SOURCE_CLIENT_ID`：來源密碼庫的 Client ID。
  - `SOURCE_CLIENT_SECRET`：來源密碼庫的 Client Secret。

  - `DEST_ACCOUNT`：目的地密碼庫的電子郵件。
  - `DEST_PASSWORD`：目的地密碼庫的密碼。
  - `DEST_CLIENT_ID`：目的地密碼庫的 Client ID。
  - `DEST_CLIENT_SECRET`：目的地密碼庫的 Client Secret。

    取得 **Client ID** 與 **Client Secret** 的方法請見[前置條件](#前置條件)。

- **伺服器設定**
  - `SOURCE_SERVER`：來源密碼庫的 Bitwarden/Vaultwarden 伺服器 URL。
  - `DEST_SERVER`：目的地密碼庫的 Bitwarden/Vaultwarden 伺服器 URL。

**注意**：來源與目的地可同時使用 Bitwarden 與 Vaultwarden。若自架 Vaultwarden 使用**自簽憑證**，請見下方[自簽憑證](#自簽憑證)一節。

- **安全參數**
  - `ENCRYPTION_PASSWORD`：加密與解密備份檔所用的密碼。

- **檔案管理**
  - `PUID`：設定檔案權限的使用者 ID。
  - `PGID`：設定檔案權限的群組 ID。
  - `ENABLE_PRUNING`：設為 `false` 時不修剪任何備份（預設 `true`）。
  - `RETENTION_DAYS`：超過此天數的舊檔案可被刪除；比此值更舊的備份會被移除。
  - `MIN_FILES`：最少保留的備份檔數量。若所有備份都超過 RETENTION_DAYS，仍會依此值保留最少數量。
  - `LOG_FILE`：日誌檔路徑（預設 `/app/logs/bitwarden-portal.log`）。若目錄不存在會自動建立。

### 建立的目錄

- **備份資料夾**
  - `backups/source`：來源密碼庫備份的位置。
  - `backups/dest`：目的地密碼庫備份的位置。
- **日誌資料夾**
  - `logs`：日誌檔輸出（`logs/bitwarden-portal.log`）。請在主機端輪替（見[Log 輪替](#log-輪替)），避免無限長大。

## 快速開始

### 前置條件

1. 必須已安裝並設定好 **🐋 Docker**。
2. 設定來源與目的地密碼庫的存取權（使用 API Key 認證）。
   - 取得兩邊的 Client ID 與 Client Secret：進入 `Account Settings` -> `Security` -> `Keys`。

### 使用 .env 檔案的 Docker Compose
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
- 將 `your-backups-folder` 換成你的備份資料夾。
- 建立 `.env` 檔並設定變數（可參考 `.env.example`）。

### 使用環境變數的 Docker Compose
```yaml
services:
    bitwarden-portal:
        image: reaper0x1/bitwarden-portal:latest
        container_name: bitwarden-portal
        environment:
            # 你的 cron 排程
            - CRON_SCHEDULE=0 0 * * *
            # 你的時區
            - TZ=Europe/Berlin
            # 用來加密與解密備份檔的密碼
            - ENCRYPTION_PASSWORD=strong-password
            # 來源 Bitwarden/Vaultwarden 的登入資訊
            - SOURCE_ACCOUNT=source@mail.com
            - SOURCE_PASSWORD=source-password
            # 這兩項在 Account Settings -> Security -> Keys
            - SOURCE_CLIENT_ID=user.xxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
            - SOURCE_CLIENT_SECRET=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
            # 來源伺服器網域／IP
            - SOURCE_SERVER=https://vault.bitwarden.com
            # 目的地 Bitwarden/Vaultwarden 的登入資訊
            - DEST_ACCOUNT=dest@mail.com
            - DEST_PASSWORD=dest-password
            # 這兩項在 Account Settings -> Security -> Keys
            - DEST_CLIENT_ID=user.xxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
            - DEST_CLIENT_SECRET=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
            # 目的地伺服器網域／IP（用自簽憑證時可為 https://vaultwarden.myserver.local）
            - DEST_SERVER=http://192.168.1.10:8888
            # 執行程序與檔案所屬的使用者
            - PUID=1000
            - PGID=1000
            # 是否啟用備份修剪（false/true）
            - ENABLE_PRUNING=true
            # 備份保留策略，超過此天數的備份會被刪除
            - RETENTION_DAYS=30
            # 若所有備份都超過 RETENTION_DAYS，至少保留此數量
            - MIN_FILES=10
        volumes:
            - your-backups-folder:/app/backups
        restart: unless-stopped
```
- 依你的環境修改環境變數。
- 將 `your-backups-folder` 換成你的備份資料夾。

### 本機建置
1. Clone 專案並進入目錄：
    ```bash
    git clone https://github.com/Reaper0x1/bitwarden-portal.git && cd bitwarden-portal
    ```
2. 建立 `.env` 檔並設定變數（可參考 `.env.example`）。
3. 啟動容器：
    ```bash
    docker compose up -d
    ```

## Roadmap
- 以 docker-compose 支援自簽憑證（不只靠本機建置）。
- ~~輸出日誌。~~（已於本 fork 實作，見 [Fork 說明](#fork-說明enzoki)）
- 附件備份與轉移。

## 自簽憑證
**[WIP]**
若你使用自簽憑證的本地網域，需要把憑證放進 `certs` 資料夾。

- **本機建置 image**：把 `.crt` 檔放進 `certs` 資料夾即可。
- **使用 Docker Hub image**：TO-DO
