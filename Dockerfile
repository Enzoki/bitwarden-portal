# bw CLI 版本必須支援新版 /api/ciphers/import 契約（Vaultwarden >= 1.37 需要 ciphers/folders/folderRelationships）
# 2026-11-29: dest 升到 Vaultwarden 1.37.5 後，image 內建的 bw 2025.3.0 送舊格式 -> Rocket 422，改為固定新版 CLI
# Vaultwarden 每次 release 都會註明 "Client compatibility"（例如 1.38.0 要求 2026.12.0+ 的新 client 功能），
# 升 Vaultwarden 前先讀 release notes；需要換 CLI 時改 BW_CLI_VERSION（可在 .env 設定，見 README「更新 Image」）。
# Base image mirrored from reaper0x1/bitwarden-portal:latest (digest sha256:a1502fa9af9537e537dc1aa6e189fd39ed8c690fd6eecbd8cb9a0ca10b26b3ea)
ARG BW_CLI_VERSION=2026.11.2
FROM enzoki/bitwarden-portal-base:sha-a1502fa9af95
ARG BW_CLI_VERSION
RUN npm install -g @bitwarden/cli@${BW_CLI_VERSION} --no-audit --no-fund
