#!/bin/zsh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/update-kit
cd .build/update-kit
if [[ ! -f Sparkle.tar.xz ]]; then
    curl -fsSL --proto '=https' --proto-redir '=https' \
        https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-2.10.1.tar.xz -o Sparkle.tar.xz
fi
echo '1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27  Sparkle.tar.xz' | shasum -a 256 -c -
tar xf Sparkle.tar.xz
