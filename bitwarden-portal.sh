#!/bin/bash

TIMESTAMP=$(date "+%Y-%m-%d_%H-%M-%S")
START_TIME=$(date +%s)
START_TIME_HUMAN=$(date '+%Y-%m-%d %H:%M:%S')

#---------------------#
# Telegram 通知配置   #
#---------------------#
TELEGRAM_BOT_TOKEN="${TELEGRAM_BOT_TOKEN:-}"
TELEGRAM_CHAT_ID="${TELEGRAM_CHAT_ID:-}"

#-------------------#
# Helper Functions  #
#-------------------#

fix_permissions() {
    local puid="$1"
    local pgid="$2"
    local folder="$3"

    chown -R "$puid:$pgid" "$folder"
}


encrypt_file() {
    local input_file="$1"
    local output_file="$2"
    local password="$3"

    local input_file_name=$(echo "$input_file" | sed 's/\/app\///g')
    local output_file_name=$(echo "$output_file" | sed 's/\/app\///g')

    echo "# Encrypting file: $input_file_name."

    openssl enc -aes-256-cbc -salt -pbkdf2 -pass pass:"$password" -in "$input_file" -out "$output_file"

    if [ $? -ne 0 ]; then
        echo "✕ Error: Failed to encrypt file $input_file."
        exit 1
    fi

    echo "# Encryption successful: $output_file_name."
}

decrypt_file() {
    local input_file="$1"
    local output_file="$2"
    local password="$3"

    local input_file_name=$(echo "$input_file" | sed 's/\/app\///g')
    local output_file_name=$(echo "$output_file" | sed 's/\/app\///g')

    echo "# Decrypting file: $input_file_name."

    openssl enc -aes-256-cbc -d -pbkdf2 -pass pass:"$password" -in "$input_file" -out "$output_file"

    if [ $? -ne 0 ]; then
        echo "✕ Error: Failed to decrypt file $input_file."
        exit 1
    fi

    echo "# Decryption successful: $output_file_name."
}

purge_folder() {
    local folder_path="$1"
    local max_files="$2"
    local retention_days="$3"

    local folder_name=$(echo "$folder_path" | sed 's/\/app\///g')

    if [ "$ENABLE_PRUNING" == "false" ]; then
        echo "# Pruning disabled, skipping..."
        return
    elif [ "$ENABLE_PRUNING" != "true" ]; then
        echo "The var ENABLE_PRUNING is invalid (only 'true' or 'false' is accepted): $ENABLE_PRUNING"
        exit 1
    fi

    echo "# Purging files in folder: $folder_name."

    all_files=$(find "$folder_path" -type f -printf "%T@ %p\n" | sort -n)
    old_files=$(find "$folder_path" -type f -mtime +"$retention_days")
    recent_files=$(find "$folder_path" -type f -mtime -"$retention_days")

    if [ -z "$all_files" ]; then
        echo "# No files found in the folder: $folder_path. Nothing to purge."
        return
    fi

    if [ -n "$recent_files" ]; then
        if [ -n "$old_files" ]; then
            echo "# Found files modified within the last $retention_days days. Deleting only older files..."
            find "$folder_path" -type f -mtime +"$retention_days" -exec rm -f {} +
        else
            echo "# No files older than $retention_days days to delete. Nothing to purge."
        fi
    else
        echo "# All files are older than $retention_days days. Keeping the most recent $max_files files..."
        echo "$all_files" | head -n -"$max_files" | awk '{print $2}' | xargs -I{} rm -f "{}"
    fi

    echo "# Purge completed for $folder_name."
}

cleanup_unencrypted() {
    echo "# Cleaning up all unencrypted backup files from temporary folder ($TEMP_FOLDER)..."
    rm -f "$TEMP_FOLDER"/*.json
}

#-------------------#
# 通知函数         #
#-------------------#
notify() {
    local message="$1"

    if [ -z "$TELEGRAM_BOT_TOKEN" ] || [ -z "$TELEGRAM_CHAT_ID" ]; then
        echo "# Telegram 未配置（TELEGRAM_BOT_TOKEN 或 TELEGRAM_CHAT_ID 为空），跳过通知。"
        return
    fi

    curl -s -X POST "https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage" \
        -d chat_id="${TELEGRAM_CHAT_ID}" \
        -d text="$message" \
        -d parse_mode="Markdown" > /dev/null 2>&1

    if [ $? -eq 0 ]; then
        echo "# Telegram 通知已发送。"
    else
        echo "# 警告：Telegram 通知发送失败。"
    fi
}

#-------------------#
# 退出处理         #
#-------------------#
finalize() {
    local exit_code=$?

    cleanup_unencrypted

    # 计算耗时
    local end_time=$(date +%s)
    local end_time_human=$(date '+%Y-%m-%d %H:%M:%S')
    local duration=$((end_time - START_TIME))
    local duration_min=$((duration / 60))
    local duration_sec=$((duration % 60))

    # 执行笔数（total_items 在 DEST REMOVE OLD 段被赋值）
    local item_count="${total_items:-0}"

    if [ $exit_code -eq 0 ]; then
        echo "########## BITWARDEN_PORTAL_SYNC_SUCCESS ##########"
        notify "✅ *Bitwarden Portal 同步成功*
开始：${START_TIME_HUMAN}
结束：${end_time_human}
耗时：${duration_min}分${duration_sec}秒
笔数：${item_count}"
    else
        echo "########## BITWARDEN_PORTAL_SYNC_FAILED (exit code: $exit_code) ##########"
        notify "❌ *Bitwarden Portal 同步失败*
开始：${START_TIME_HUMAN}
结束：${end_time_human}
耗时：${duration_min}分${duration_sec}秒
进度：${CURRENT_ITEM:-0}/${item_count}
退出码：${exit_code}
请检查容器日志确认原因。"
    fi

    exit $exit_code
}

trap cleanup_unencrypted SIGINT SIGTERM
trap finalize EXIT


#------#
# INIT #
#------#

echo "# bw CLI version: $(bw --version 2>/dev/null | tail -1)"

SOURCE_FOLDER="/app/backups/source"
DEST_FOLDER="/app/backups/dest"

mkdir -p "$SOURCE_FOLDER"
if [ $? -ne 0 ]; then
    echo "✕ Error: Failed to create folder /backups/source."
    exit 1
fi

mkdir -p "$DEST_FOLDER"
if [ $? -ne 0 ]; then
    echo "✕ Error: Failed to create folder /backups/dest."
    exit 1
fi

TEMP_FOLDER="/tmp/bitwarden_unencrypted"
mkdir -p "$TEMP_FOLDER"
if [ $? -ne 0 ]; then
    echo "✕ Error: Failed to create temporary folder $TEMP_FOLDER."
    exit 1
fi

# ============================================================
# Log output: everything from here on is also appended to $LOG_FILE
# (default /app/logs/bitwarden-portal.log; override with the LOG_FILE env var)
# ============================================================
LOG_FILE="${LOG_FILE:-/app/logs/bitwarden-portal.log}"
LOG_DIR="$(dirname "$LOG_FILE")"
mkdir -p "$LOG_DIR" || echo "✕ Error: Failed to create log folder $LOG_DIR." >&2
exec > >(tee -a "$LOG_FILE") 2>&1

echo "# Cleaning up any existing unencrypted backup files..."
rm -f "$TEMP_FOLDER"/*.json

echo "########## Start of Backup process ##########"

echo "# Fixing permissions on backups folder..."
fix_permissions "$PUID" "$PGID" "/app/backups"

sleep 1


#--------#
# BACKUP #
#--------#

echo "# Start Time: $(date)"

SOURCE_EXPORT_OUTPUT_BASE="bw_export_source_"
SOURCE_NEW_FILENAME="$SOURCE_EXPORT_OUTPUT_BASE$TIMESTAMP.json"
SOURCE_OUTPUT_FILE_PATH="$TEMP_FOLDER/$SOURCE_NEW_FILENAME"
ENCRYPTED_SOURCE_OUTPUT_FILE_PATH="$SOURCE_FOLDER/$SOURCE_NEW_FILENAME.enc"


#--------------#
# SOURCE PURGE #
#--------------#

purge_folder "$SOURCE_FOLDER" "$MIN_FILES" "$RETENTION_DAYS"
sleep 1


#--------------#
# SOURCE LOGIN #
#--------------#

echo "# Logging out from Bitwarden..."
bw logout >/dev/null

export BW_CLIENTID=${SOURCE_CLIENT_ID}
export BW_CLIENTSECRET=${SOURCE_CLIENT_SECRET}

echo "# Logging into Source server..."
bw config server "$SOURCE_SERVER"

bw login "$SOURCE_ACCOUNT" --apikey --raw

if [ $? -ne 0 ]; then
    printf "\n"
    echo "✕ Error: Failed to log in to source server with account ${SOURCE_ACCOUNT} at ${SOURCE_SERVER}."
    exit 1
fi

printf '\n'

echo "# Unlocking the vault..."
SOURCE_SESSION=$(bw unlock "$SOURCE_PASSWORD" --raw)

if [ -z "$SOURCE_SESSION" ]; then
    echo "✕ Error: No source session retrieved. Check your source credentials and try again."
    exit 1
fi

echo "# Synchronizing the vault..."
bw sync --session "$SOURCE_SESSION"
printf '\n'


#---------------#
# SOURCE EXPORT #
#---------------#

echo "# Exporting all items..."
bw --session "$SOURCE_SESSION" export --raw --format json > "$SOURCE_OUTPUT_FILE_PATH"

if [ $? -ne 0 ]; then
    echo "✕ Error: Failed to export data."
    exit 1
fi

fix_permissions "$PUID" "$PGID" "$SOURCE_OUTPUT_FILE_PATH"

#-----------------------#
# SOURCE EXPORT ENCRYPT #
#-----------------------#

encrypt_file "$SOURCE_OUTPUT_FILE_PATH" "$ENCRYPTED_SOURCE_OUTPUT_FILE_PATH" "$ENCRYPTION_PASSWORD"
fix_permissions "$PUID" "$PGID" "$ENCRYPTED_SOURCE_OUTPUT_FILE_PATH"

echo "# Removed unencrypted file."
rm -f "$SOURCE_OUTPUT_FILE_PATH"

sleep 1

#---------------#
# SOURCE LOGOUT #
#---------------#
echo "# Locking the vault..."
bw lock
echo ""

echo "# Logging out from Bitwarden..."
bw logout >/dev/null

unset BW_CLIENTID
unset BW_CLIENTSECRET

echo "########## End of Backup process ##########"

sleep 1


#---------#
# RESTORE #
#---------#

echo "########## Start of Restore process ##########"

DEST_EXPORT_OUTPUT_BASE="bw_export_dest_"
DEST_NEW_FILENAME="$DEST_EXPORT_OUTPUT_BASE$TIMESTAMP.json"
DEST_OUTPUT_FILE_PATH="$TEMP_FOLDER/$DEST_NEW_FILENAME"
ENCRYPTED_DEST_OUTPUT_FILE_PATH="$DEST_FOLDER/$DEST_NEW_FILENAME.enc"


#------------#
# DEST PURGE #
#------------#

purge_folder "$DEST_FOLDER" "$MIN_FILES" "$RETENTION_DAYS"
sleep 1

#------------#
# DEST LOGIN #
#------------#

export BW_CLIENTID=${DEST_CLIENT_ID}
export BW_CLIENTSECRET=${DEST_CLIENT_SECRET}

echo "# Logging into Dest server..."
bw config server "$DEST_SERVER"

bw login "$DEST_ACCOUNT" --apikey --raw

if [ $? -ne 0 ]; then
    echo "✕ Error: Failed to log in to destination server with account ${DEST_ACCOUNT} at ${DEST_SERVER}."
    exit 1
fi

printf '\n'

echo "# Unlocking the vault..."
DEST_SESSION=$(bw unlock "$DEST_PASSWORD" --raw)

if [ -z "$DEST_SESSION" ]; then
    echo "✕ Error: No destination session retrieved. Check your destination credentials and try again."
    exit 1
fi

echo "# Synchronizing the vault..."
bw sync --session "$DEST_SESSION"
printf '\n'


#-------------#
# DEST EXPORT #
#-------------#

echo "# Exporting current items from destination vault..."
bw --session "$DEST_SESSION" export --raw --format json > "$DEST_OUTPUT_FILE_PATH"

if [ $? -ne 0 ]; then
    echo "✕ Error: Failed to export data."
    exit 1
fi

fix_permissions "$PUID" "$PGID" "$DEST_OUTPUT_FILE_PATH"

#---------------------#
# DEST EXPORT ENCRYPT #
#---------------------#

echo "# Encrypting exported file..."
encrypt_file "$DEST_OUTPUT_FILE_PATH" "$ENCRYPTED_DEST_OUTPUT_FILE_PATH" "$ENCRYPTION_PASSWORD"
fix_permissions "$PUID" "$PGID" "$ENCRYPTED_DEST_OUTPUT_FILE_PATH"

sleep 1

#-----------------#
# DEST REMOVE OLD #
#-----------------#

echo "# Removing items from the destination vault... This might take some time."

### FOLDERS
total_folders=$(jq '.folders | length' "$DEST_OUTPUT_FILE_PATH")

if [ -z "$total_folders" ] || [ "$total_folders" -eq 0 ]; then
    echo "# No folders found to delete."
else
    current_folder=0
    for id in $(jq -r '.folders[]? | .id' "$DEST_OUTPUT_FILE_PATH"); do
        current_folder=$((current_folder + 1))
        echo "# Deleting folder [$current_folder/$total_folders]"
        bw --session "$DEST_SESSION" --raw delete -p folder "$id"
    done
    echo "# Folders deleted successfully."
fi

sleep 1

### ITEMS
total_items=$(jq '.items | length' "$DEST_OUTPUT_FILE_PATH")
total_items=${total_items:-0}

if [ -z "$total_items" ] || [ "$total_items" -eq 0 ]; then
    echo "# No items found to delete."
else
    current_item=0
    for id in $(jq -r '.items[]? | .id' "$DEST_OUTPUT_FILE_PATH"); do
        current_item=$((current_item + 1))
        CURRENT_ITEM=$current_item
        echo "# Deleting item [$current_item/$total_items]"
        bw --session "$DEST_SESSION" --raw delete -p item "$id"
    done
    echo "# Items deleted successfully."
fi

sleep 1

### ATTACHMENTS
total_attach=$(jq '.attachments | length' "$DEST_OUTPUT_FILE_PATH")

if [ -z "$total_attach" ] || [ "$total_attach" -eq 0 ]; then
    echo "# No attachments found to delete."
else
    current_attach=0
    for id in $(jq -r '.attachments[]? | .id' "$DEST_OUTPUT_FILE_PATH"); do
        current_attach=$((current_attach + 1))
        echo "# Deleting attachment [$current_attach/$total_attach]"
        bw --session "$DEST_SESSION" --raw delete -p attachment "$id"
    done
    echo "# Attachments deleted successfully."
fi

echo "# Vault purged successfully."
echo "# Total removed -> Folders:[${total_folders:-"0"}] - Items:[${total_items:-"0"}] - Attachments:[${total_attach:-"0"}]"

echo "# Removed unencrypted file"
rm -f "$DEST_OUTPUT_FILE_PATH"

sleep 1

#---------------------------#
# DEST IMPORT SOURCE BACKUP #
#---------------------------#

DEST_LATEST_BACKUP="$ENCRYPTED_SOURCE_OUTPUT_FILE_PATH"
DECRYPTED_SOURCE_OUTPUT_FILE_PATH="$TEMP_FOLDER/$SOURCE_NEW_FILENAME"

echo "# Decrypting the latest backup..."
decrypt_file "$DEST_LATEST_BACKUP" "$DECRYPTED_SOURCE_OUTPUT_FILE_PATH" "$ENCRYPTION_PASSWORD"
fix_permissions "$PUID" "$PGID" "$DECRYPTED_SOURCE_OUTPUT_FILE_PATH"

echo "# Importing the decrypted backup: $DECRYPTED_SOURCE_OUTPUT_FILE_PATH"
bw --session "$DEST_SESSION" --raw import bitwardenjson "$DECRYPTED_SOURCE_OUTPUT_FILE_PATH"
if [ $? -ne 0 ]; then
    echo "✕ Error: Failed to import data."
    exit 1
fi

rm -f "$DECRYPTED_SOURCE_OUTPUT_FILE_PATH"
echo "# Decrypted backup imported and removed."


#-------------#
# DEST LOGOUT #
#-------------#

echo "# Locking the vault and logout from destination server..."
bw lock > /dev/null
bw logout > /dev/null

echo "########## End of Restore Process ##########"

unset BW_CLIENTID
unset BW_CLIENTSECRET
