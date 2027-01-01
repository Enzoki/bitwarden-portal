# Bitwarden Portal
Automate backup and restore between Bitwarden and/or Vaultwarden vault.

[English](README.md) | [繁體中文](README.zh-TW.md) | [简体中文](README.zh-CN.md)

<p align="center">
  <img src="logo.png" alt=""/>
</p>

![Docker Image Version](https://img.shields.io/docker/v/reaper0x1/bitwarden-portal?label=Docker%20Image)
[![Github - Official](https://img.shields.io/badge/Github-Official-2dba4e?logo=github)](https://github.com/Reaper0x1/bitwarden-portal)

## Table of Contents
- [Description](#description)
- [Features](#features)
- [Fork Notes (Enzoki)](#fork-notes-enzoki)
  - [Updating the Image](#updating-the-image)
  - [Log rotation](#log-rotation)
- [How It Works](#how-it-works)
- [Manual Recovery Process](#manual-recovery-process)
- [Environment Variables](#environment-variables)
- [Getting Started](#getting-started)
  - [Prerequisites](#prerequisites)
  - [Docker Compose with .env file](#docker-compose-with-env-file)
  - [Docker Compose with env variables](#docker-compose-with-env-variables)
  - [Build Locally](#build-locally)
- [Roadmap](#roadmap)
- [[WIP] Self-Signed Certificate](#self-signed-certificate)

## Description

The goal of this project was to create a backup process of a Bitwarden vault to a self-hosted Vaultwarden instance, ensuring there is always a copy in case the official Bitwarden becomes unavailable.

This docker image automates the **backup** and **restore** process for a Bitwarden vault. It provides functionalities for exporting, encrypting, and managing backup versions.
Additionally, the script securely deletes outdated files while maintaining a minimum number of recent backups.

**✅ This script works for Bitwarden as well as Vaultwarden**


## Features

- **🕛 Automated Backup**: Exports vault data in JSON format with CRON schedule.
- **🔒 File Encryption**: Protects backup files with AES-256-CBC encryption using a password.
- **🧹 Cleanup of Old Backups**: Removes outdated files based on customizable retention policies.
- **🤖 Automated Restore**: Decrypts and imports backups into another Bitwarden vault.
- **📂 Complete Vault Management**: Deletes folders, items, and attachments in the destination before restoring.
- **😊 Compatibility**: Uses Bitwarden API Key for secure vault access.
- **✒️ Self-Signed certificate**: Supports self-signed certificates for local domain.
- ❌ Does not support attachments backup
- **🔄 Manual Recovery**: Allows manual decryption and import of backups into a Bitwarden or Vaultwarden vault, facilitating data recovery if needed.
- **📝 Log output**: Every run writes its output both to the container log (stdout) and to a log file (default `/app/logs/bitwarden-portal.log`, override with `LOG_FILE`).

## Fork Notes (Enzoki)

This fork builds on upstream [Reaper0x1/bitwarden-portal](https://github.com/Reaper0x1/bitwarden-portal) and adds:

- **Log output** (`📝`): persistent log file under `/app/logs` plus stdout.
- **Telegram notifications**: success / failure notifications when `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` are set.
- **Tailscale sidecar**: `docker-compose.yml` runs `tailscale/tailscale` beside the portal (`network_mode: "service:tailscale"`) so the container can reach a private destination.
- **Pinned Bitwarden CLI**: the `Dockerfile` pins `@bitwarden/cli@2026.11.1` (Vaultwarden ≥ 1.37 requires the newer import payload).
- **Published image**: `enzoki/bitwarden-portal:bw2026.11.1` (also `:latest`) on Docker Hub, built from this repo's `Dockerfile` (`build: .` in `docker-compose.yml`). Its base image is mirrored as `enzoki/bitwarden-portal-base:sha-a1502fa9af95`, so rebuilds no longer depend on upstream's Docker Hub repo.

### Updating the Image

1. (Only when upgrading the Bitwarden CLI) bump the version in `Dockerfile` and the image tag in `docker-compose.yml` so they match.
2. Pull this repo's latest changes, if you deployed from a clone:
   ```bash
   cd /root/composes/bitwarden-portal
   git pull
   ```
3. Rebuild the image, pulling the latest base image:
   ```bash
   docker compose build --pull
   ```
4. Recreate the containers so they pick up the rebuilt image:
   ```bash
   docker compose up -d
   ```
5. Verify:
   ```bash
   docker compose ps
   docker logs --tail 20 bitwarden-portal
   ```
6. (Optional) remove the old dangling image:
   ```bash
   docker image prune -f
   ```

To run a sync right away instead of waiting for `CRON_SCHEDULE`:
```bash
docker exec bitwarden-portal /app/backup.sh
```

Prefer the prebuilt image? Replace `image:` with `enzoki/bitwarden-portal:bw2026.11.1` (or `:latest`) in `docker-compose.yml` and run `docker compose pull && docker compose up -d` instead of building locally.

### Log rotation

The script appends to `/app/logs/bitwarden-portal.log` (mounted from `./logs`, i.e. `/root/composes/bitwarden-portal/logs` in this deployment). Rotate it on the host so it cannot fill the disk, e.g. `/etc/logrotate.d/bitwarden-portal`:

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

## How It Works

1. **Source Vault Backup**
   - Exports the vault in JSON format.
   - Encrypts the exported file.
   - Deletes outdated files while retaining recent backups.

2. **Destination Vault Cleanup**
   - Exports the current content of the destination vault.
   - Deletes folders, items, and attachments.

3. **Destination Vault Restore**
   - Decrypts the latest source vault backup.
   - Imports the decrypted backup into the destination vault.

## Manual Recovery Process
To restore your vault from the encrypted backup files, follow these instructions:

1. **Locate the Encrypted Backup File**  
   Ensure you have the latest encrypted backup file, which should be in the format `<BACKUP_FILE.enc>`.

2. **Decrypt the Backup**  
   Open your terminal and run the following command to decrypt the backup:
   ```bash
   openssl enc -aes-256-cbc -d -pbkdf2 -pass pass:"<YOUR_ENCRYPTION_PASSWORD>" -in "<BACKUP_FILE.enc>" -out "<output_file_name.json>"

  - Replace `<YOUR_ENCRYPTION_PASSWORD>` with the password you used to encrypt the backup.
  - Replace `<BACKUP_FILE.enc>` with the name of your encrypted backup file.
  - Replace `<output_file_name.json>` with the desired name for the decrypted JSON output file.

3. **Import the Decrypted File**  
   After executing the command, the decrypted JSON file will be created in your current directory. You can then import this JSON file into your Bitwarden or Vaultwarden vault.  
   **Note**: If the vault already contains the same items, duplicates will be added to the vault.


## Environment Variables
The script uses the following environment variables for backup and restore configuration:

- **Script Config**
  - `CRON_SCHEDULE`: Your backup cron schedule (Default: `0 0 * * *` = every day at 00:00)   
    You can generate one at [crontab.guru](https://crontab.guru/).

- **Authentication**
  - `SOURCE_ACCOUNT`: Email for the source vault.
  - `SOURCE_PASSWORD`: Password for the source vault.
  - `SOURCE_CLIENT_ID`: Client ID for the source vault.
  - `SOURCE_CLIENT_SECRET`: Client Secret for the source vault.

  - `DEST_ACCOUNT`: Email for the destination vault.
  - `DEST_PASSWORD`: Password for the destination vault.
  - `DEST_CLIENT_ID`: Client ID for the destination vault.
  - `DEST_CLIENT_SECRET`: Client Secret for the destination vault.

    See [prerequisites](#prerequisites) for how to get **Client ID** and **Client Secret**.

- **Server Configuration**
  - `SOURCE_SERVER`: URL of the Bitwarden/Vaultwarden server for the source vault.
  - `DEST_SERVER`: URL of the Bitwarden/Vaultwarden server for the destination vault.  

**Note**: You can use both Bitwarden and Vaultwarden for source and destination. If your are using a self-hosted Vaultwarden with a **self-signed certificate** for the domain see [Self-Signed Certificate](#self-signed-certificate) section below.

- **Security Parameters**
  - `ENCRYPTION_PASSWORD`: Password used to encrypt and decrypt backup files.

- **File Management**
  - `PUID`: User ID to set file permissions.
  - `PGID`: Group ID to set file permissions.
  - `ENABLE_PRUNING`: If set to `false` no backups will be pruned. (Default: `true`)
  - `RETENTION_DAYS`: Number of days after which outdated files can be deleted. Backups older than this value will be deleted.
  - `MIN_FILES`: Minimum number of backup files to retain. If all your backups are older than RETENTION_DAYS, keep the minimum files based on this value.
  - `LOG_FILE`: Path of the log file (Default: `/app/logs/bitwarden-portal.log`). The directory is created if missing.

### Directories Created

- **Backup Folders**
  - `backups/source`: Folder for source vault backups.
  - `backups/dest`: Folder for destination vault backups.
- **Log Folder**
  - `logs`: Log file output (`logs/bitwarden-portal.log`). Rotate it on the host (see [Log rotation](#log-rotation)) so it cannot grow without bound.


## Getting Started

### Prerequisites

1. **🐋 Docker** must be installed and configured.
2. Configure access for source and destination vaults (using API Key credentials).
    - To get both source and destination Client ID and Client Secret you need to go in `Account Settings` -> `Security` -> `Keys`.

### Docker Compose with .env file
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
- Change `your-backups-folder` to your backup folder.
- Create a `.env` file and set the variables. (See `.env.example` as reference)

### Docker Compose with env variables
```yaml
services:
    bitwarden-portal:
        image: reaper0x1/bitwarden-portal:latest
        container_name: bitwarden-portal
        environment:
            # Put your cron schedule. 
            - CRON_SCHEDULE=0 0 * * *
            # Your timezone.
            - TZ=Europe/Berlin
            # This is the password used to encrypt and decrypt the backup files.
            - ENCRYPTION_PASSWORD=strong-password
            # Your Bitwarden/Vaultwarden SOURCE login info.
            - SOURCE_ACCOUNT=source@mail.com
            - SOURCE_PASSWORD=source-password
            # You can find these two in Account Settings -> Security -> Keys.
            - SOURCE_CLIENT_ID=user.xxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
            - SOURCE_CLIENT_SECRET=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
            # Your source server domain/IP.
            - SOURCE_SERVER=https://vault.bitwarden.com
            # Your Bitwarden/Vaultwarden DESTINATION login info.
            - DEST_ACCOUNT=dest@mail.com
            - DEST_PASSWORD=dest-password
            # You can find these two in Account Settings -> Security -> Keys.
            - DEST_CLIENT_ID=user.xxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
            - DEST_CLIENT_SECRET=xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx
            # Your source server domain/IP.
            - DEST_SERVER=http://192.168.1.10:8888 # Can be https://vaultwarden.myserver.local if using self-signed certificate.
            # The users belongs to process and files.
            - PUID=1000
            - PGID=1000
            # Enable/Disable backups pruning (false/true)
            - ENABLE_PRUNING=true
            # Your retention policy for backup files. Backup older than this value will be deleted.
            - RETENTION_DAYS=30
            # If all your backups are older than RETENTION_DAYS, keep the following minimum files.
            - MIN_FILES=10
        volumes:
            - your-backups-folder:/app/backups
        restart: unless-stopped
```
- Change env variables to match your setup.
- Change `your-backups-folder` to your backup folder.

### Build Locally
1. Clone the repo and enter the directory:  
    ```bash
    git clone https://github.com/Reaper0x1/bitwarden-portal.git && cd bitwarden-portal
    ```
2. Create a `.env` file and set the variables. (See `.env.example` as reference)
3. Start the container:  
    ```bash
    docker compose up -d
    ```
    
## Roadmap
- Self-signed certificate with docker-compose (not only by local build).
- ~~Output logs.~~ (implemented in this fork, see [Fork Notes](#fork-notes-enzoki))
- Attachments backup and transfer.

## Self-Signed Certificate
**[WIP**]  
If you are using a local domain with a self-signed certificate for SSL, you need to put your certificate inside the `Certs` folder.

- **Build image locally**: just put the `.crt` file inside the `certs` folder.
- **Using Docker Hub Image**: TO-DO
