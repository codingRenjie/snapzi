#!/bin/sh
# 把项目根目录的 .env 拷进 App 包。密钥不提交。编译阶段在资源拷贝之后运行。
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}"
mkdir -p "$DEST"
if [ -f "$ROOT/.env" ]; then
    cp "$ROOT/.env" "$DEST/secrets.env"
else
    printf 'OPENAI_API_KEY=\nOPENAI_IMAGE_MODEL=\n' > "$DEST/secrets.env"
fi
