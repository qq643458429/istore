# PBR-M1 的 iStoreOS 固件（内置 OpenClash）

## 结论：可以用 GitHub 编译

本机是 Windows，安全策略禁用了 WSL，也没有 Docker / 编译器，因此无法在这台机器上真正跑 make。iStoreOS 官方自己就是用 GitHub Actions 编译的，所以把编译流程搬到云端 Ubuntu 即可，不需要你准备 Linux 机器。

本目录内容：

| 文件/目录 | 作用 |
| --- | --- |
| `.github/workflows/build-pbr-m1.yml` | GitHub Actions 云端编译流程 |
| `pbr-m1.config` | 编译配置种子：PBR-M1 单板 + iStore 界面 + OpenClash |
| `build.sh` | 如果你有本地 Ubuntu，直接跑这个脚本 |
| `firmware/` | 已编译成功的固件产物（从 GitHub Artifacts 下载解压） |
| `reference/` | 调研时下载的官方 x86 config.seed，仅供参考，非交付物 |

> 仓库地址：`https://github.com/qq643458429/istore`。推送 `pbr-m1.config` 或 workflow 文件会自动触发重新编译。

## 已核实的关键信息

- 设备：PandoraBox **PBR-M1**，MT7621A 双核 880MHz，MT7603E(2.4G) + MT7612E(5G)，USB3.0 + eSATA。
- iStoreOS 源码 `istoreos-24.10` 分支中已有设备定义 `d-team_pbr-m1`，`IMAGE_SIZE := 32448k`，按 **32MB SPI Flash** 布局；刷机前请确认你的板子确为 32MB（见下方刷机注意事项）。
- 该分支的 feeds 已包含 iStore 软件中心（`github.com/linkease/istore`）和 argon 等第三方源；只需再添加 `vernesong/OpenClash` 源。
- OpenClash 当前版本 0.48.002，`PKGARCH:=all`，依赖 `dnsmasq-full / bash / curl / ca-bundle / ip-full / ruby / ruby-yaml / kmod-tun / unzip`，配置里已全部显式声明。
- OpenClash 本体**不含代理内核**；刷机后需在插件内「版本更新」下载 mihomo 内核，并自备订阅配置。

## 用 GitHub Actions 编译（推荐）

1. 登录 GitHub，点右上角 `+` → `New repository`，仓库名随意（例如 `istoreos-pbr-m1`），选 Public 或 Private 均可，不要勾选初始化 README。
2. 在这个新仓库里点 `Add file` → `Create new file`，文件名填 `.github/workflows/build-pbr-m1.yml`，把本目录同名文件的内容粘贴进去并提交。
3. 再点 `Add file` → `Upload files`，上传 `pbr-m1.config` 和 `build.sh`（后者可选，但建议一起传）。
4. 进入仓库的 `Actions` 标签页，左侧选中工作流「编译 iStoreOS - PBR-M1 (OpenClash)」，点右侧 `Run workflow` → 分支选 `main`/`master` → 再点绿色 `Run workflow`。
5. 等待约 1～2 小时（GitHub 免费 runner 为 4 核；第一次要下载交叉编译工具链）。可在运行中看实时日志。
6. 运行结束后，在该次运行的页面底部 `Artifacts` 里下载 `istoreos-pbr-m1-openclash` 压缩包，解压得到：
   - `istoreos-ramips-mt7621-d-team_pbr-m1-squashfs-sysupgrade.bin`（约 20MB，正式刷机包）
   - `istoreos-ramips-mt7621-d-team_pbr-m1-initramfs-kernel.bin`（约 19MB，内存启动/救砖用）
   - `profiles.json` / `config.buildinfo`（校验用）

> **注意：该设备定义没有生成 `factory.bin`**（mt7621.mk 中未定义 factory 布局），所以不存在"直接从原厂刷 factory"的镜像。原厂/PandoraBox 刷机请按下面「刷机注意事项」的 initramfs 中转流程操作。

> 如果运行失败，打开失败步骤的日志；本工作流也会自动上传 `build-logs` 产物。最常见原因是镜像超过 32MB 布局，按下面「裁剪」处理。

## 本地 Ubuntu 编译

```bash
sudo apt-get update   # 依赖见 build.sh 中的 INSTALL_DEPS 分支
INSTALL_DEPS=1 ./build.sh
# 或已装好依赖：JOBS=8 ./build.sh
```

产物在 `istoreos-pbr-m1-build/openwrt/bin/targets/ramips/mt7621/`。

## 刷机注意事项

- **先确认 flash 真的是 32MB**（`cat /proc/mtd` 或在 U-Boot 里看 `Flash: W25Q256`）。16MB 板子不能用这个镜像。
- **已是 iStoreOS/OpenWrt**：直接刷 `squashfs-sysupgrade.bin`，建议 `sysupgrade -n`（不保留配置）。
- **从 PandoraBox 原厂刷入**：本固件无 `factory.bin`。推荐流程：先通过 U-Boot 的 TFTP/`loadb` 把 `initramfs-kernel.bin` 载入内存启动（不写 Flash），进入临时系统后再 `sysupgrade -n squashfs-sysupgrade.bin` 固化。若你的 U-Boot 支持 Web 恢复，也可用 initramfs 镜像先引导。
- 刷机前务必确认 Flash 是 32MB，并备份原厂固件（ART/EEPROM 分区）。
- 源码里标注了 `DEVICE_COMPAT_VERSION := 1.1`：**swconfig 时代的旧配置无法自动迁移到 DSA**，升级后需要重新配置网络，别指望旧设置原样保留。
- 首次进后台默认地址 `192.168.1.1`，账号 `root`；24.10 分支首次登录会要求设置密码。
- OpenClash 需要「服务 → OpenClash → 插件设置 → 版本更新」下载内核；插件不含任何订阅，请自行准备。

## 体积不够时怎么裁剪

编辑 `pbr-m1.config`，删除（或行首加 `#`）这些行后重新跑 Actions：

1. `CONFIG_PACKAGE_luci-app-store=y`（iStore 软件中心，约 1MB）
2. `CONFIG_PACKAGE_luci-i18n-base-zh-cn=y`（中文语言包）
3. 最后才考虑整个 OpenClash 段（那就违背本次需求了）

注意：设备自带的 `kmod-ata-ahci / kmod-mt7603 / kmod-mt76x2 / kmod-mmc-mtk / kmod-usb3 / kmod-usb-ledtrig-usbport`（并移除 `uboot-envtools`）来自设备的 `DEVICE_PACKAGES`，不要动，否则 Wi-Fi / USB3 / eSATA / TF 卡会失效。以实际 `profiles.json` 为准。

## 合规说明

OpenClash 与 mihomo 均为开源项目，本固件仅用于合法的网络技术学习与研究；使用时请遵守所在地区的法律法规和网络管理规定，订阅与线路请自行合规获取。
