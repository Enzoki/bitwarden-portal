# bw CLI 版本必須支援新版 /api/ciphers/import 契約（Vaultwarden >= 1.37 需要 ciphers/folders/folderRelationships）
# 2026-11-29: dest 升到 Vaultwarden 1.37.5 後，image 內建的 bw 2025.3.0 送舊格式 -> Rocket 422，改為固定新版 CLI
FROM reaper0x1/bitwarden-portal:latest
RUN npm install -g @bitwarden/cli@2026.11.1 --no-audit --no-fund
