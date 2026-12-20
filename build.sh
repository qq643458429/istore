#!/usr/bin/env bash
# 在本地 Ubuntu/Debian 上编译 iStoreOS for PandoraBox PBR-M1 + OpenClash
# 用法:
#   INSTALL_DEPS=1 ./build.sh     # 首次运行，顺带安装依赖（需要 sudo）
#   JOBS=8 ./build.sh             # 指定并发数
set -euo pipefail

BRANCH="${BRANCH:-istoreos-24.10}"
JOBS="${JOBS:-$(nproc)}"
WORKDIR="${WORKDIR:-$(pwd)/istoreos-pbr-m1-build}"
SEED="$(cd "$(dirname "$0")" && pwd)/pbr-m1.config"

if [ "${INSTALL_DEPS:-0}" = "1" ]; then
  sudo apt-get update
  sudo apt-get install -y --no-install-recommends \
    build-essential clang flex bison g++ gawk gcc-multilib g++-multilib \
    gettext git libncurses-dev libssl-dev python3 python3-setuptools \
    rsync swig unzip zlib1g-dev file wget ccache subversion \
    libelf-dev liblzma-dev xz-utils zstd cpio time perl
fi

mkdir -p "$WORKDIR"
cd "$WORKDIR"

if [ ! -d openwrt/.git ]; then
  git clone --depth 1 --branch "$BRANCH" \
    https://github.com/istoreos/istoreos.git openwrt
fi
cd openwrt

if [ ! -f feeds.conf ]; then
  sed -i 's/^src-git-full /src-git /' feeds.conf.default
  grep -q 'vernesong/OpenClash' feeds.conf.default || \
    echo 'src-git openclash https://github.com/vernesong/OpenClash.git;master' >> feeds.conf.default
fi

./scripts/feeds update -a
./scripts/feeds install -a
./scripts/feeds install luci-app-openclash

cp "$SEED" .config
make defconfig

# 兼容新旧两种符号格式：24.10 实际生效的是旧格式 CONFIG_TARGET_<subtarget>_DEVICE_<dev>
if grep -q '^CONFIG_TARGET_DEVICE_ramips_mt7621_DEVICE_d-team_pbr-m1=y' .config; then
  echo "设备符号(新格式)已选中"
elif grep -q '^CONFIG_TARGET_ramips_mt7621_DEVICE_d-team_pbr-m1=y' .config; then
  echo "设备符号(旧格式)已选中"
else
  echo "ERROR: PBR-M1 设备未选中"; exit 1
fi
grep -q '^CONFIG_PACKAGE_luci-app-openclash=y' .config || {
  echo "ERROR: OpenClash 未选中，请检查依赖"; exit 1; }

echo "===== 实际生效配置 ====="
./scripts/diffconfig.sh | head -150

for i in 1 2 3; do
  make download -j"$JOBS" && break
  echo "下载未完成，第 $i 次重试..."
done

make -j"$JOBS" || make -j1 V=s

echo "===== 固件产物 ====="
ls -lh bin/targets/ramips/mt7621/*pbr-m1*.bin
echo "目录: $WORKDIR/openwrt/bin/targets/ramips/mt7621/"
