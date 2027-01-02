#!/bin/bash
set -e

if [[ -f .env ]]; then
  set -a
  source .env
  set +a
fi

: "${BOT_TOKEN:?BOT_TOKEN belum di-set}"
: "${CHAT_ID:?CHAT_ID belum di-set}"

START_TIME=$(date +%s)

upload_telegram() {
  local exit_code=$?
  local Devices="mido"
  local end_time duration minutes seconds zip caption

  if [[ $exit_code -ne 0 ]]; then
    status="FAILED (exit $exit_code)"
  fi

  end_time=$(date +%s)
  duration=$((end_time - START_TIME))
  minutes=$((duration / 60))
  seconds=$((duration % 60))
  caption=$(printf 'Devices=mido %s\nBuild Time: %sm %ss' "$status" "$minutes" "$seconds")

  zip=$(ls -t out/Firefly-afterflare-*.zip 2>/dev/null | head -n 1 || true)

  if [[ -n "$zip" && -f "$zip" ]]; then
    curl --fail --silent --show-error --max-time 300 \
      -X POST "https://api.telegram.org/bot${BOT_TOKEN}/sendDocument" \
      -F chat_id="${CHAT_ID}" \
      -F document=@"$zip" \
      -F caption="$caption" || true
  else
    curl --fail --silent --show-error --max-time 60 \
      -X POST "https://api.telegram.org/bot${BOT_TOKEN}/sendMessage" \
      -d chat_id="${CHAT_ID}" \
      -d text="$caption"$'\n'"(ZIP not found)" || true
  fi
}

trap upload_telegram EXIT

CLANG_DIR="$HOME/clang-aosp11/clang-r383902b"
GCC64_DIR="$HOME/gcc64"
GCC32_DIR="$HOME/gcc32"
DEFCONFIG="vendor/mido_defconfig"
OUT_DIR="out"

export USE_CCACHE=1
export CCACHE_EXEC=$(which ccache)
export ARCH=arm64
export SUBARCH=arm64
export KBUILD_BUILD_USER="karbit"
export KBUILD_BUILD_HOST="RIVER STONES"
export PATH="$CLANG_DIR/bin:$GCC64_DIR/bin:$GCC32_DIR/bin:$PATH"

ZIP_NAME="Firefly-afterflare-$(date +%Y%m%d-%H%M).zip"
AK3_DIR="$(pwd)/../anykernel-mido"

mkdir -p "$OUT_DIR"

echo ">>> Loading Defconfig ($DEFCONFIG)..."
make O="$OUT_DIR" ARCH=arm64 "$DEFCONFIG"

echo ">>> Start Compile Kernel with ccache..."
make -j$(nproc --all) O="$OUT_DIR" \
    ARCH=arm64 \
    CC="ccache clang" \
    CLANG_TRIPLE=aarch64-linux-gnu- \
    CROSS_COMPILE=aarch64-linux-android- \
    CROSS_COMPILE_ARM32=arm-linux-androideabi-

IMAGE="$OUT_DIR/arch/arm64/boot/Image.gz-dtb"

ccache -s

kernel="out/arch/arm64/boot/Image.gz-dtb"
if [[ -f "$kernel" ]]; then
  echo -e "\n====================================="
  echo -e "COMPILE SUCCESSFUL"
  echo -e "-------------------------------------"
  
  rm -f "$AK3_DIR"/Image.gz-dtb "$AK3_DIR"/Firefly-afterflare*.zip

  cp "$kernel" "$AK3_DIR/Image.gz-dtb"
  (
    cd "$AK3_DIR"
    zip -r9 "$ZIP_NAME" . -x '.git/*' 'README.md' '*placeholder'
  )
  mv "$AK3_DIR/$ZIP_NAME" out/
fi
