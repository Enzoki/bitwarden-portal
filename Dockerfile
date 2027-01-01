# bw CLI 版本必須支援新版 /api/ciphers/import 契約（Vaultwarden >= 1.37 需要 ciphers/folders/folderRelationships）
# 2026-11-29: dest 升到 Vaultwarden 1.37.5 後，image 內建的 bw 2025.3.0 送舊格式 -> Rocket 422，改為固定新版 CLI
# Base image mirrored from reaper0x1/bitwarden-portal:latest (digest sha256:a1502fa9af9537e537dc1aa6e189fd39ed8c690fd6eecbd8cb9a0ca10b26b3ea)
FROM enzoki/bitwarden-portal-base:sha-a1502fa9af95
RUN npm install -g @bitwarden/cli@2026.11.1 --no-audit --no-fund
