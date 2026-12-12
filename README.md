# Boox P6 Pro 小彩马 Root 指南 / Root Guide

> 大概是全网第一个文石 P6 Pro 小彩马（国内版）固件 4.1.x Root 及 Magisk 修复方案，以及 OTA 升级到 4.3.1 保留 Root 的做法
>
> Root + Magisk fix for Boox P6 Pro 小彩马 (Chinese domestic version) on firmware 4.1.x, and keeping root across the OTA to 4.3.1

[![Device](https://img.shields.io/badge/Device-Boox_P6_Pro_小彩马-blue)]()
[![Android](https://img.shields.io/badge/Android-13-green)]()
[![SoC](https://img.shields.io/badge/SoC-SM7225_(Snapdragon_750G)-red)]()
[![Firmware](https://img.shields.io/badge/Firmware-4.1.1%20%7C%204.3.1-orange)]()
[![Root](https://img.shields.io/badge/Root-Magisk-brightgreen)]()

**[English Guide](#english-guide)**

---

# 中文指南

## 目录

- [概述](#概述)
- [设备信息](#设备信息)
- [准备工作](#准备工作)
- [第一部分：备份](#第一部分备份)
- [第二部分：解锁 Bootloader](#第二部分解锁-bootloader)
- [第三部分：Magisk Root](#第三部分magisk-root)
- [第四部分：修复 Magisk App 崩溃](#第四部分修复-magisk-app-崩溃)
- [第五部分：OTA 升级并保留 Root](#第五部分ota-升级并保留-root)
- [恢复方法](#恢复方法)
- [技术分析](#技术分析)
- [已知问题](#已知问题)
- [兼容性](#兼容性)
- [相关项目](#相关项目)
- [致谢](#致谢)

---

## 概述

本指南记录了在固件 4.1.1 (2025-12-27) 的文石 P6 Pro 小彩马（国内版，Android 13）上完成 Root 的完整过程。该设备在 Bootloader 模式下似乎不能使用标准的 `fastboot flashing unlock`，通过高通 EDL（紧急下载模式）直接修改 `devinfo` 分区来解锁 Bootloader，然后刷入 Magisk 修补过的 boot 镜像。

此外，文石 4.1 固件在 `ActivityManagerService` 中引入了一个 Bug，导致 Magisk App 启动时崩溃。本指南包含一个 Magisk 模块，通过对 framework 的单字节补丁修复此问题。

第五部分记录了 2026 年 12 月通过官方 OTA 从 4.1.1 升级到 4.3.1、同时保留 Bootloader 解锁和 Root 的做法。

---

## 设备信息

| 属性 | 值 |
|---|---|
| 设备 | Boox P6 Pro 小彩马（国内版） |
| Android 版本 | 13 |
| 固件版本 | 4.1.1(2025-12-27)；已通过 OTA 升级到 4.3.1(2026-12-08) 并保留 Root，见第五部分 |
| SoC | Qualcomm SM7225 (Snapdragon 750G) |
| HWID | `0x0013f0e1` |
| 存储类型 | UFS |
| 分区方案 | A/B slots (LUN 4) |
| EDL Loader | `palma2pro.bin`（与 Palma 2 Pro 通用） |

---

## 准备工作

### 工具

- **[bkerler/edl](https://github.com/bkerler/edl)** — 高通 EDL 工具，用于读写分区
- **[Magisk](https://github.com/topjohnwu/Magisk/releases)** — Root 方案（已测试 v30.6）
- **ADB & Fastboot** — Android 平台工具
- **EDL Loader** — `palma2pro.bin`（来自 [Kisuke 的 Palma 2 Pro 指南](https://github.com/Kisuke-CZE/Palma_2_Pro-tips#rooting-palma-2-pro)）
- **FP4 ABL** — `abl-fp4.img`（Fairphone 4 的 Android Bootloader，用于临时替换）

### 在 macOS 上安装 edl

```bash
brew install libusb git python3
git clone https://github.com/bkerler/edl.git
cd edl
git submodule update --init --recursive
pip3 install -r requirements.txt --break-system-packages

# 如果 pylzma 编译失败（macOS 常见问题）：
grep -v pylzma requirements.txt | pip3 install -r /dev/stdin --break-system-packages
```

> **注意：** 如果 pip 安装失败，可在仓库目录下用 `python3 edl` 替代所有 `edl` 命令。安装成功就直接 `edl` 。

### 进入 EDL 模式

```bash
adb reboot edl
```

屏幕会变黑，这是正常的。

---

## 第一部分：备份

> ⚠️ **不要跳过此步骤。一定一定要备份。**

### 1.1 验证设备

```bash
adb reboot edl
python3 edl --loader=palma2pro.bin --memory=ufs printgpt
```

确认能看到 LUN 4 上的分区，包括 `boot_a`、`boot_b`、`abl_a`、`abl_b`、`vbmeta_a`、`vbmeta_b`、`devinfo`。

### 1.2 检查活动槽位

```bash
adb shell getprop ro.boot.slot_suffix
# 预期输出: _a
```

### 1.3 全盘备份

```bash
mkdir stock_partitions_backup
python3 edl --loader=palma2pro.bin --memory=ufs rl stock_partitions_backup/ --skip=userdata
```

大约需要 15 分钟，生成约 9GB 的分区镜像文件。

### 1.4 关键分区备份

```bash
mkdir stock_backup

python3 edl --loader=palma2pro.bin --memory=ufs r abl_a stock_backup/abl_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r abl_b stock_backup/abl_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r boot_a stock_backup/boot_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r boot_b stock_backup/boot_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r vbmeta_a stock_backup/vbmeta_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r vbmeta_b stock_backup/vbmeta_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r vbmeta_system_a stock_backup/vbmeta_system_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r vbmeta_system_b stock_backup/vbmeta_system_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r recovery_a stock_backup/recovery_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r recovery_b stock_backup/recovery_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r devinfo stock_backup/devinfo.img
```

预期文件大小：

| 文件 | 大小 |
|---|---|
| abl_a/b.img | ~1.0 MB |
| boot_a/b.img | ~96 MB |
| recovery_a/b.img | ~96 MB |
| vbmeta_a/b.img | ~64 KB |
| vbmeta_system_a/b.img | ~64 KB |
| devinfo.img | ~4 KB |

> **继续操作前，务必将 `stock_backup/` 和 `stock_partitions_backup/` 备份好。**

---

## 第二部分：解锁 Bootloader

### 为什么不用 Fastboot？

文石 P6 Pro 小彩马在 Bootloader 模式似乎无法使用 `fastboot flashing unlock` ——无论在 macOS 还是 Windows 上，`fastboot devices` 都没有输出。通过 EDL 直接修改 `devinfo` 分区来绕过此限制，效果等同于 fastboot 解锁。

### 2.1 刷入 FP4 ABL（临时）

Fairphone 4 使用相同的 SM7225 SoC，其 ABL 可以在 Android 设置中启用 OEM 解锁开关。

```bash
# 进入 EDL
adb reboot edl

# 刷入 FP4 ABL 到两个槽位
python3 edl --loader=palma2pro.bin --memory=ufs w abl_a abl-fp4.img
python3 edl --loader=palma2pro.bin --memory=ufs w abl_b abl-fp4.img

# 重启
python3 edl --loader=palma2pro.bin reset
```

### 2.2 启用 OEM 解锁

重启后，进入 Android 原生设置（不是文石设置）：

```bash
adb shell am start -n com.android.settings/.DevelopmentSettingsDashboardActivity
```

进入 **System → Developer options → 打开 OEM unlocking**。

### 2.3 修改 devinfo 分区

`devinfo` 分区使用标准高通格式。偏移 `0x0D` 是 `is_unlocked` 标志位，`0x0E` 是 `is_unlock_critical`。将两者都设为 `0x01`。

```bash
# 复制并修改
cp stock_backup/devinfo.img devinfo_unlocked.img
printf '\x01' | dd of=devinfo_unlocked.img bs=1 seek=13 conv=notrunc
printf '\x01' | dd of=devinfo_unlocked.img bs=1 seek=14 conv=notrunc

# 验证 — 应显示 0x0D-0x0F 处为 01 01 01
xxd devinfo_unlocked.img | head -1
# 预期: 00000000: 414e 4452 4f49 442d 424f 4f54 2101 0101  ANDROID-BOOT!...
```

devinfo 结构：

```
偏移    字段                        出厂值   解锁后
0x00    Magic "ANDROID-BOOT!"       —       —
0x0D    is_unlocked                 0x00    0x01
0x0E    is_unlock_critical          0x00    0x01
0x0F    is_charger_screen_enabled   0x01    0x01
```

### 2.4 刷入修改后的 devinfo

```bash
adb reboot edl
python3 edl --loader=palma2pro.bin --memory=ufs w devinfo devinfo_unlocked.img
python3 edl --loader=palma2pro.bin reset
```

### 2.5 恢复出厂设置

修改 devinfo 后，设备会启动到 Android Recovery，显示"无法加载 Android 系统"。这是正常的——与标准 fastboot 解锁行为一致。选择 **Factory data reset**（恢复出厂设置）继续。

> ⚠️ **数据清除不可避免。开始前请务必务必备份重要数据。**

---

## 第三部分：Magisk Root

### 3.1 重置后设置

1. 完成初始设备设置
2. 启用开发者选项：**设置 → 关于设备 → 连续点击版本号 7 次**
3. 启用 USB 调试：**设置 → Developer options → USB debugging**

### 3.2 安装 Magisk 并修补 Boot

```bash
# 推送原始 boot 镜像到设备
adb push stock_backup/boot_a.img /sdcard/
```

在设备上安装 Magisk APK。

在 Magisk App 中：
1. 点击 **Install**
2. 选择 **Select and Patch a File**
3. 选择 `/sdcard/boot_a.img`
4. 等待修补完成

```bash
# 将修补后的镜像拉回电脑
adb pull /sdcard/Download/magisk_patched-*.img boot_a_patched.img
```

### 3.3 通过 EDL 刷入修补后的 Boot

```bash
adb reboot edl
python3 edl --loader=palma2pro.bin --memory=ufs w boot_a boot_a_patched.img
python3 edl --loader=palma2pro.bin reset
```

### 3.4 验证 Root

```bash
adb shell su -c id
# 预期: uid=0(root) gid=0(root) groups=0(root) context=u:r:magisk:s0
```

设备屏幕上应该弹出超级用户授权弹窗。

### 3.5 恢复原版 ABL

> ⚠️ **确认 Root 成功后立即执行此步骤。FP4 ABL 仅临时需要。**

```bash
adb reboot edl
python3 edl --loader=palma2pro.bin --memory=ufs w abl_a stock_backup/abl_a.img
python3 edl --loader=palma2pro.bin --memory=ufs w abl_b stock_backup/abl_b.img
python3 edl --loader=palma2pro.bin reset
```

> 刷回的必须是**你自己这台设备**在第一部分备份的 `abl_a.img`、`abl_b.img`。原厂 ABL 认 devinfo 里的解锁标记：升级到 4.3.1 后，原厂 ABL 下开机仍然显示已解锁（`verifiedbootstate=orange`）。

Root 已完成。`su` 正常工作，Magisk 守护进程运行中。但 Magisk App 会卡在启动画面——这是文石固件 4.1 起的 Bug（4.3.1 仍在）。修复方法见第四部分。

---

## 第四部分：修复 Magisk App 崩溃

### 问题

在文石固件 4.1 上，Magisk App 卡在启动画面。Root 本身正常工作（`su -c id` 返回 uid=0），但 Magisk 管理界面无法使用。这是影响多款文石设备的已知问题：
- [Magisk #9319](https://github.com/topjohnwu/Magisk/issues/9319) — Boox Note Air 3C，固件 4.1
- [BooxPalma2RootGuide #8](https://github.com/jdkruzr/BooxPalma2RootGuide/issues/8) — Palma 2，固件 4.1

### 安装修复

从 [Releases](https://github.com/dynamicfire/boox-ams-fix/releases/) 页面下载 `boox-ams-fix-v2.0.zip`，然后：

```bash
# 推送模块到设备
adb push boox-ams-fix-v2.0.zip /sdcard/

# 通过 Magisk 命令行安装（因为 Magisk App 无法使用）
adb shell su -c 'magisk --install-module /sdcard/boox-ams-fix-v2.0.zip'

# 重启
adb reboot
```

重启后，Magisk App 应该能正常启动。

### 模块详情

```
id=boox-ams-fix
name=Boox AMS NullPointerException Fix
version=v2.0
author=玄昼
```

v2.0 在安装时读取本机的原厂 `services.jar` 现场修补（只改 1 个字节），不再附带任何设备的 jar，所以适用于不同机型和固件；系统更新后第一次开机会自动重新修补。修补后的文件通过 Magisk 的 systemless overlay 挂载，不修改实际的系统分区。详见 [boox-ams-fix](https://github.com/dynamicfire/boox-ams-fix)。

> 旧的 v1.0 附带的是 P6 Pro 4.1 的整个 `services.jar`，不要用在其他设备或固件上。

### 卸载

```bash
adb shell su -c 'rm -rf /data/adb/modules/boox-ams-fix'
adb reboot
```

---

## 第五部分：OTA 升级并保留 Root

> 2026 年 12 月实测：4.1.1（2025-12-27）→ 4.3.1（`2026-12-08_21-40_4.3.1-rel_1208_89ae01bdd`，完整包）。升级后 Bootloader 仍是解锁状态（开机 `verifiedbootstate=orange`），Magisk 30.6 + Zygisk、`boox-ams-fix` v2.0、`boox-telecom-fix` v1.4 都正常。

### 5.1 先知道的几件事

- **OTA 不改 devinfo**，Bootloader 保持解锁，升级前不需要重新上锁。
- **文石的更新程序装完会立刻重启**，中间没有机会像平常那样在 Magisk 里「安装到未使用的槽位」。要么按 5.3 拦住这次重启，在重启前把新 boot 修补好；要么让它重启进没有 Root 的新系统，事后用 EDL 修补（5.9）。
- **虚拟 A/B 没有后悔药**：新系统第一次成功开机后会合并快照，旧槽的系统分区被覆盖，没法再切回旧固件。第一部分的备份不含 `super`，不能用来降级；想留退路，升级前另外备份 `super`（很大）。
- **升级前停用会替换系统文件的旧模块**：`boox-ams-fix` v1.0、`boox-telecom-fix` v1.3 及更早。它们带的 jar 只对应 4.1，挂到新系统上可能开不了机：
  ```bash
  adb shell su -c 'touch /data/adb/modules/boox-ams-fix/disable'
  adb shell su -c 'touch /data/adb/modules/boox-telecom-fix/disable'
  ```
  `boox-ams-fix` v2.0 和 `boox-telecom-fix` v1.4 不用停用，新系统第一次开机时它们会自己适配。
- **升级过程中保持接电、亮屏**：文石熄屏后会杀后台进程。可以临时用 `adb shell svc power stayon usb`，升级完用 `adb shell svc power stayon false` 改回。

### 5.2 下载升级包

设置 → 更多设置 → 系统更新 → 下载。升级包下载到 `/sdcard/update.upx`。

> ⚠️ 点「升级」之前不要动这个文件（不要改名、不要建硬链接）。实测第一次点「升级」几秒后就报「固件与型号不匹配或已损坏」，更新程序还把包删了（错误码 105，解密失败），原因没有确认。要留副本就用 `cp` 拷一份到别处。遇到这个错误时，把副本拷回 `/sdcard/update.upx`，可以用命令重新触发：
> ```bash
> adb shell su -c 'am start-foreground-service -n com.onyx.android.onyxotaservice/.OnyxOtaService -a onyx.intent.action.OTA_START --es path /storage/emulated/0/update.upx'
> ```

### 5.3 拦住自动重启

更新程序（`com.onyx.android.onyxotaservice`）先把 `update.upx` 解密成 `/data/local/assets/update.zip`，交给 `update_engine` 安装，装完就重启。本仓库的 [`ota/otawatch.sh`](ota/otawatch.sh) 会在 `update_engine` 打开这个 zip 之后强行停掉更新程序；`update_engine` 照样在后台装完，只是没人重启了。

```bash
adb push ota/otawatch.sh /data/local/tmp/
adb shell su -c 'setsid nohup sh /data/local/tmp/otawatch.sh >/dev/null 2>&1 </dev/null &'
```

然后在设备上点「升级」。脚本日志在 `/data/local/tmp/otawatch.log`。

> 实测时用的脚本还多做了一件事：给解密出的 zip 建硬链接留副本。公开的这份去掉了这部分，其余逻辑相同。

### 5.4 等安装完成

```bash
adb shell su -c 'grep -h "successfully applied" /data/misc/update_engine_log/*'
```

出现 `Update successfully applied, waiting to reboot.` 就装好了。这时**不要重启**。

### 5.5 读出新 boot 并核对

新系统装在另一个槽。先看当前槽：

```bash
adb shell getprop ro.boot.slot_suffix
# 例如输出 _a，新系统就在 _b。下面以 _b 为例
```

```bash
adb shell su -c 'dd if=/dev/block/by-name/boot_b of=/data/local/tmp/boot_new.img'
adb shell su -c 'sha256sum /data/local/tmp/boot_new.img'
adb shell su -c 'grep -h "PartitionInfo new boot" /data/misc/update_engine_log/*'
```

两个 sha256 必须一致（日志里是大写，比对时不分大小写）。把这份新的原厂 boot 拉回电脑保存，救砖时要用：

```bash
adb pull /data/local/tmp/boot_new.img boot_b_stock_new.img
```

### 5.6 用 Magisk 修补

用设备上已经装好的 Magisk 在命令行修补：

```bash
adb shell su -c 'rm -rf /data/local/tmp/mp && cp -r /data/adb/magisk /data/local/tmp/mp && cd /data/local/tmp/mp && BOOTMODE=true KEEPVERITY=true KEEPFORCEENCRYPT=true RECOVERYMODE=false ./busybox sh boot_patch.sh /data/local/tmp/boot_new.img'
```

得到 `/data/local/tmp/mp/new-boot.img`。

> 4.3.1 上 Magisk App 主页的「Ramdisk」显示「否」，root 实际来自修补过的 boot，不影响使用。App 里的「安装」在 4.3.1 上没有测试过，修补 boot 建议用上面的命令行做法。

### 5.7 写入新槽并核对

OTA 装完后，新槽的 boot 分区被设成了只读，直接 `dd` 会写入 0 字节。先改成可写，写完再改回只读：

```bash
adb shell su -c 'B=/dev/block/by-name/boot_b; blockdev --setrw $B && dd if=/data/local/tmp/mp/new-boot.img of=$B && blockdev --setro $B'
adb shell su -c 'head -c $(stat -c %s /data/local/tmp/mp/new-boot.img) /dev/block/by-name/boot_b | sha1sum; sha1sum /data/local/tmp/mp/new-boot.img'
```

两个 sha1 一致再继续。

### 5.8 重启

```bash
adb reboot
```

第一次开机会停在锁屏，输入密码解锁后，`update_engine` 自动标记升级成功并合并快照（几十秒）。然后检查：

```bash
adb shell su -c id                                                  # uid=0(root)
adb shell getprop ro.boot.slot_suffix                               # _b
adb shell su -c 'grep -o "verifiedbootstate=[a-z]*" /proc/cmdline'  # orange
```

最后删掉 `/data/local/tmp` 下的 `boot_new.img`、`mp/`、`otawatch.sh`，以及 `/sdcard/update.upx`（如果还在）。

### 5.9 没拦住，已经重启进了新系统

这时暂时没有 Root，但 Magisk App 还在：

1. 进 EDL 读出新槽的 boot：`python3 edl --loader=palma2pro.bin --memory=ufs r boot_b boot_b_stock_new.img`
2. 推到设备上，用 Magisk App 的「安装 → 选择并修补一个文件」修补（同 3.2）
3. 用 EDL 刷回：`python3 edl --loader=palma2pro.bin --memory=ufs w boot_b magisk_patched.img`，再 `python3 edl --loader=palma2pro.bin reset`

这条路在 4.3.1 上没有实测。

### 5.10 救砖

刷了修补后的 boot 开不了机时，用 EDL 把 5.5 保存的原厂 boot 刷回新槽：

```bash
python3 edl --loader=palma2pro.bin --memory=ufs w boot_b boot_b_stock_new.img
python3 edl --loader=palma2pro.bin reset
```

---

## 恢复方法

EDL 模式固化在高通 SoC 的 ROM 中，无论软件状态如何都可以进入。只要有备份和 EDL loader，就可以随时恢复。

### 完全恢复到出厂状态

```bash
adb reboot edl

python3 edl --loader=palma2pro.bin --memory=ufs w abl_a stock_backup/abl_a.img
python3 edl --loader=palma2pro.bin --memory=ufs w abl_b stock_backup/abl_b.img
python3 edl --loader=palma2pro.bin --memory=ufs w boot_a stock_backup/boot_a.img
python3 edl --loader=palma2pro.bin --memory=ufs w boot_b stock_backup/boot_b.img
python3 edl --loader=palma2pro.bin --memory=ufs w vbmeta_a stock_backup/vbmeta_a.img
python3 edl --loader=palma2pro.bin --memory=ufs w vbmeta_b stock_backup/vbmeta_b.img
python3 edl --loader=palma2pro.bin --memory=ufs w devinfo stock_backup/devinfo.img
python3 edl --loader=palma2pro.bin reset
```

### 仅移除 Magisk 模块

```bash
adb shell su -c 'rm -rf /data/adb/modules/boox-ams-fix'
adb reboot
```

### 禁用所有 Magisk 模块

```bash
adb shell su -c 'magisk --remove-modules'
adb reboot
```

---

## 技术分析

文石 P6 Pro 小彩马使用原版 ABL 时，进入 Bootloader 模式后不初始化 USB，即使刷入 FP4 ABL（可启用 OEM 解锁开关），Bootloader 的 USB 仍然不工作。

### devinfo 分区结构

```
偏移    大小   字段                        描述
0x00    13    Magic                      "ANDROID-BOOT!" 魔术头
0x0D    1     is_unlocked                0=锁定, 1=解锁
0x0E    1     is_unlock_critical         0=锁定, 1=解锁
0x0F    1     is_charger_screen_enabled  0=禁用, 1=启用
0x90    1     verity_mode                值为 0x01
```

这是标准的高通 devinfo 格式。修改偏移 0x0D 和 0x0E 处的字节等效于 `fastboot flashing unlock` + `fastboot flashing unlock_critical`。

### 文石 Framework Bug 分析

文石在 `services.jar` 的 `ActivityManagerService` 的 `addPackageDependency()` 方法末尾添加了 `UpdateWebViewUsedPkgsAction` 代码。该代码追踪哪些应用正在使用 WebView，可能是为了优化墨水屏刷新策略。Bug 在于 `ProcessRecord` 的 null 和非 null 两条代码路径都汇聚到这段追踪代码，而该代码无条件访问 `processRecord.info.packageName`，缺少空指针检查。

正常运行时，所有应用进程都在 PidMap 中有记录，所以 `ProcessRecord` 不会为 null。只有 Magisk 的 root 守护进程（uid 0，以 `RootServerMain` 运行）没有在 PidMap 中注册，从而暴露了这个空指针 Bug。

### DEX 字节码补丁详情

```
文件:     classes.dex（services.jar 内）
方法:     ActivityManagerService.addPackageDependency()
偏移:     0x002b2f14

原始字节码:
  38 01 33 00    if-eqz v1, +0x33    ; null → 跳转到文石 WebView 代码

修补后字节码:
  38 01 3F 00    if-eqz v1, +0x3F    ; null → 跳转到 return-void

变更:     1 字节 (0x33 → 0x3F)
效果:     当 ProcessRecord 为 null 时跳过文石 WebView 追踪代码
```

修补后，重新计算了 DEX 的 SHA-1 签名（偏移 0x0C，20 字节）和 Adler32 校验和（偏移 0x08，4 字节）以保持文件完整性。

---

## 已知问题

| 问题 | 状态 | 解决方案 |
|---|---|---|
| 固件 4.1 起 Magisk App 卡在启动画面（4.3.1 仍在） | ✅ 已修复 | 安装 `boox-ams-fix` v2.0 |
| 文石更新程序装完 OTA 立即重启，来不及修补新 boot | ✅ 有办法 | 见第五部分 5.3 |
| 4.3.1 上 Magisk App 主页「Ramdisk」显示「否」 | ℹ️ 不影响使用 | 修补 boot 用 5.6 的命令行做法 |
| 固件 4.2 上解锁后卡在 fastboot | ❓ 未解决 | 作者没有测试过 4.2，见 [#1](https://github.com/dynamicfire/boox-p6pro-root/issues/1) |
| fastboot USB 不工作 | ⚠️ 硬件限制（？） | 使用 EDL 进行所有分区操作 |

---

## 兼容性

本指南在文石 P6 Pro 小彩马（国内版）上开发和测试：在固件 4.1.1 上完成 Root，之后通过 OTA 升级到 4.3.1 并保留 Root。固件 4.2 没有测试过。它也可能适用于其他使用相同 SM7225 SoC 和固件 4.1 的文石设备，包括：

- Boox Palma 2 Pro（已确认相同 HWID `0x0013f0e1`）
- Boox Note Air 3C（已报告相同的 Magisk 崩溃 Bug）
- 其他使用 SM7225 且固件版本为 4.1 的文石设备

`boox-ams-fix` v2.0 在安装时修补本机自己的 `services.jar`，不再限于某个固件版本或机型。旧的 v1.0 附带的 jar 只对应 P6 Pro 4.1，不要用在其他设备或固件上。

---

## 相关项目

- **[boox-ams-fix](https://github.com/dynamicfire/boox-ams-fix)** — 修复文石 4.1 及以后固件上 Magisk App 卡在启动画面（v2.0 在本机现场修补，适用于不同机型和固件）
- **[boox-telecom-fix](https://github.com/dynamicfire/boox-telecom-fix)** — 解锁被软件封锁的电话和短信功能（国内版小彩马，v1.4 支持 4.3.1）

---

## 致谢

- **[Kisuke](https://github.com/Kisuke-CZE/Palma_2_Pro-tips#rooting-palma-2-pro)** — 原始 Palma 2 Pro Root 方法和 EDL loader
- **[bkerler/edl](https://github.com/bkerler/edl)** — 高通 EDL 工具
- **[topjohnwu/Magisk](https://github.com/topjohnwu/Magisk)** — Root 方案
- **[jdkruzr/BooxPalma2RootGuide](https://github.com/jdkruzr/BooxPalma2RootGuide)** — 参考指南

---

使用本指南风险自负。作者不对任何设备损坏承担责任。

---
---

# English Guide

## Table of Contents

- [Overview](#overview)
- [Device Info](#device-info)
- [Prerequisites](#prerequisites)
- [Part 1: Backup](#part-1-backup)
- [Part 2: Bootloader Unlock](#part-2-bootloader-unlock)
- [Part 3: Root with Magisk](#part-3-root-with-magisk)
- [Part 4: Fix Magisk App Crash](#part-4-fix-magisk-app-crash)
- [Part 5: OTA Update Keeping Root](#part-5-ota-update-keeping-root)
- [Recovery](#recovery)
- [Technical Analysis](#technical-analysis-1)
- [Known Issues](#known-issues-1)
- [Compatibility](#compatibility)
- [Related Projects](#related-projects)
- [Credits](#credits)

---

## Overview

This guide documents the complete process of rooting the Boox P6 Pro 小彩马 (Chinese domestic version) running Android 13 with firmware 4.1. The standard `fastboot flashing unlock` method does not work on this device because the bootloader mode does not initialize USB. Instead, I use Qualcomm EDL (Emergency Download Mode) to directly modify the `devinfo` partition to unlock the bootloader, then flash a Magisk-patched boot image.

Additionally, Boox firmware 4.1 introduces a bug in `ActivityManagerService` that causes Magisk app to crash on launch. This guide includes a Magisk module that fixes this issue with a single-byte patch to the framework.

Part 5 documents updating from 4.1.1 to 4.3.1 with the official OTA in December 2026 while keeping the bootloader unlocked and root.

---

## Device Info

| Property | Value |
|---|---|
| Device | Boox P6 Pro 小彩马 (Chinese domestic) |
| Android Version | 13 |
| Firmware | 4.1.1 (2025-12-27); updated over OTA to 4.3.1 (2026-12-08) keeping root, see Part 5 |
| SoC | Qualcomm SM7225 (Snapdragon 750G) |
| HWID | `0x0013f0e1` |
| Storage | UFS |
| Partition Layout | A/B slots (LUN 4) |
| EDL Loader | `palma2pro.bin` (same as Palma 2 Pro) |

---

## Prerequisites

### Tools

- **[bkerler/edl](https://github.com/bkerler/edl)** — Qualcomm EDL tool for reading/writing partitions
- **[Magisk](https://github.com/topjohnwu/Magisk/releases)** — Root solution (v30.6 tested)
- **ADB & Fastboot** — Android platform tools
- **EDL Loader** — `palma2pro.bin` (from [Kisuke's Palma 2 Pro guide](https://github.com/Kisuke-CZE/Palma_2_Pro-tips#rooting-palma-2-pro))
- **FP4 ABL** — `abl-fp4.img` (Fairphone 4 Android Bootloader, for temporary bootloader replacement)

### Installing edl on macOS

```bash
brew install libusb git python3
git clone https://github.com/bkerler/edl.git
cd edl
git submodule update --init --recursive
pip3 install -r requirements.txt --break-system-packages

# If pylzma fails to compile (common on macOS):
grep -v pylzma requirements.txt | pip3 install -r /dev/stdin --break-system-packages
```

> **Note:** If `pip install -U .` fails, you can run edl directly from the repo: `python3 edl --help`

### Entering EDL Mode

```bash
adb reboot edl
```

The screen will go black. This is normal — EDL mode has no display output.

---

## Part 1: Backup

> ⚠️ **CRITICAL: Do not skip this step. Backups are your safety net.**

### 1.1 Verify Device

```bash
adb reboot edl
python3 edl --loader=palma2pro.bin --memory=ufs printgpt
```

Confirm you see partitions including `boot_a`, `boot_b`, `abl_a`, `abl_b`, `vbmeta_a`, `vbmeta_b`, `devinfo` on LUN 4.

### 1.2 Check Active Slot

```bash
adb shell getprop ro.boot.slot_suffix
# Expected output: _a
```

### 1.3 Full Partition Backup

```bash
mkdir stock_partitions_backup
python3 edl --loader=palma2pro.bin --memory=ufs rl stock_partitions_backup/ --skip=userdata
```

This takes ~15 minutes and creates ~9GB of partition images.

### 1.4 Critical Partition Backup

```bash
mkdir stock_backup

python3 edl --loader=palma2pro.bin --memory=ufs r abl_a stock_backup/abl_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r abl_b stock_backup/abl_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r boot_a stock_backup/boot_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r boot_b stock_backup/boot_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r vbmeta_a stock_backup/vbmeta_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r vbmeta_b stock_backup/vbmeta_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r vbmeta_system_a stock_backup/vbmeta_system_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r vbmeta_system_b stock_backup/vbmeta_system_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r recovery_a stock_backup/recovery_a.img
python3 edl --loader=palma2pro.bin --memory=ufs r recovery_b stock_backup/recovery_b.img
python3 edl --loader=palma2pro.bin --memory=ufs r devinfo stock_backup/devinfo.img
```

Expected sizes:

| File | Size |
|---|---|
| abl_a/b.img | ~1.0 MB |
| boot_a/b.img | ~96 MB |
| recovery_a/b.img | ~96 MB |
| vbmeta_a/b.img | ~64 KB |
| vbmeta_system_a/b.img | ~64 KB |
| devinfo.img | ~4 KB |

> **Copy both `stock_backup/` and `stock_partitions_backup/` to an external drive before proceeding.**

---

## Part 2: Bootloader Unlock

### Why Not Fastboot?

The Boox P6 Pro does not initialize USB in bootloader mode, making `fastboot flashing unlock` impossible — `fastboot devices` returns nothing regardless of OS (macOS/Windows) or cable. I bypass this by directly modifying the `devinfo` partition via EDL, which achieves the same result.

### 2.1 Flash FP4 ABL (Temporary)

The Fairphone 4 uses the same SM7225 SoC. Its ABL enables the OEM unlock toggle in Android settings.

```bash
# Enter EDL
adb reboot edl

# Flash FP4 ABL to both slots
python3 edl --loader=palma2pro.bin --memory=ufs w abl_a abl-fp4.img
python3 edl --loader=palma2pro.bin --memory=ufs w abl_b abl-fp4.img

# Reboot
python3 edl --loader=palma2pro.bin reset
```

### 2.2 Enable OEM Unlocking

After reboot, open Android Settings (not Boox Settings):

```bash
adb shell am start -n com.android.settings/.DevelopmentSettingsDashboardActivity
```

Navigate to **System → Developer options → Enable OEM unlocking**.

### 2.3 Modify devinfo Partition

The `devinfo` partition uses the standard Qualcomm format. Offset `0x0D` is the `is_unlocked` flag and `0x0E` is `is_unlock_critical`. I set both to `0x01`.

```bash
# Copy and modify
cp stock_backup/devinfo.img devinfo_unlocked.img
printf '\x01' | dd of=devinfo_unlocked.img bs=1 seek=13 conv=notrunc
printf '\x01' | dd of=devinfo_unlocked.img bs=1 seek=14 conv=notrunc

# Verify — should show 01 01 01 at bytes 0x0D-0x0F
xxd devinfo_unlocked.img | head -1
# Expected: 00000000: 414e 4452 4f49 442d 424f 4f54 2101 0101  ANDROID-BOOT!...
```

The devinfo structure:

```
Offset  Field                       Stock   Unlocked
0x00    Magic "ANDROID-BOOT!"       —       —
0x0D    is_unlocked                 0x00    0x01
0x0E    is_unlock_critical          0x00    0x01
0x0F    is_charger_screen_enabled   0x01    0x01
```

### 2.4 Flash Modified devinfo

```bash
adb reboot edl
python3 edl --loader=palma2pro.bin --memory=ufs w devinfo devinfo_unlocked.img
python3 edl --loader=palma2pro.bin reset
```

### 2.5 Factory Reset

After the devinfo unlock, the device will boot into Android Recovery showing "Cannot load Android system. Your data may be corrupt." This is expected — same behavior as a standard fastboot unlock. Select **Factory data reset** to proceed.

> ⚠️ **Data wipe is unavoidable. Back up important data before starting.**

---

## Part 3: Root with Magisk

### 3.1 Setup After Reset

1. Complete initial device setup
2. Enable Developer Options: **Settings → About → Tap Build Number 7 times**
3. Enable USB Debugging: **Settings → Developer options → USB debugging**

### 3.2 Install Magisk & Patch Boot

```bash
# Push stock boot image to device
adb push stock_backup/boot_a.img /sdcard/
```

Install Magisk APK on the device (download from browser or sideload).

In Magisk app:
1. Tap **Install**
2. Select **Select and Patch a File**
3. Choose `/sdcard/boot_a.img`
4. Wait for patching to complete

```bash
# Pull patched image back to computer
adb pull /sdcard/Download/magisk_patched-*.img boot_a_patched.img
```

### 3.3 Flash Patched Boot via EDL

```bash
adb reboot edl
python3 edl --loader=palma2pro.bin --memory=ufs w boot_a boot_a_patched.img
python3 edl --loader=palma2pro.bin reset
```

### 3.4 Verify Root

```bash
adb shell su -c id
# Expected: uid=0(root) gid=0(root) groups=0(root) context=u:r:magisk:s0
```

A Superuser authorization dialog should appear on the device screen.

### 3.5 Restore Original ABL

> ⚠️ **Do this immediately after confirming root works. FP4 ABL is only needed temporarily.**

```bash
adb reboot edl
python3 edl --loader=palma2pro.bin --memory=ufs w abl_a stock_backup/abl_a.img
python3 edl --loader=palma2pro.bin --memory=ufs w abl_b stock_backup/abl_b.img
python3 edl --loader=palma2pro.bin reset
```

> Flash back the `abl_a.img` and `abl_b.img` that **your own device** produced in Part 1. The stock ABL honours the unlock flag in devinfo: after the update to 4.3.1, the device still boots as unlocked (`verifiedbootstate=orange`) on the stock ABL.

Root is now complete. `su` works and the Magisk daemon is running. However, the Magisk app will be stuck on the splash screen — this is a Boox bug since firmware 4.1 (still present in 4.3.1). See Part 4 for the fix.

---

## Part 4: Fix Magisk App Crash

### The Problem

On Boox firmware 4.1, the Magisk app freezes on the splash screen. Root itself works fine (`su -c id` returns uid=0), but the Magisk Manager UI is unusable. This is a known issue affecting multiple Boox devices:
- [Magisk #9319](https://github.com/topjohnwu/Magisk/issues/9319) — Boox Note Air 3C, firmware 4.1
- [BooxPalma2RootGuide #8](https://github.com/jdkruzr/BooxPalma2RootGuide/issues/8) — Palma 2, firmware 4.1

### Install the Fix

Download `boox-ams-fix-v2.0.zip` from the [Releases](https://github.com/dynamicfire/boox-ams-fix/releases/) page, then:

```bash
# Push module to device
adb push boox-ams-fix-v2.0.zip /sdcard/

# Install via Magisk CLI (since Magisk app is broken)
adb shell su -c 'magisk --install-module /sdcard/boox-ams-fix-v2.0.zip'

# Reboot
adb reboot
```

After reboot, Magisk app should launch normally.

### Module Details

```
id=boox-ams-fix
name=Boox AMS NullPointerException Fix
version=v2.0
author=玄昼
```

v2.0 reads the device's own stock `services.jar` at install time and patches it in place (1 byte). It ships no jar from any device, so it works across models and firmware builds, and the first boot after a system update patches again automatically. The patched file is mounted through Magisk's systemless overlay without modifying the actual system partition. See [boox-ams-fix](https://github.com/dynamicfire/boox-ams-fix).

> The old v1.0 shipped the whole `services.jar` from a P6 Pro on firmware 4.1. Don't use it on any other device or firmware.

### Uninstall

```bash
adb shell su -c 'rm -rf /data/adb/modules/boox-ams-fix'
adb reboot
```

---

## Part 5: OTA Update Keeping Root

> Tested in December 2026: 4.1.1 (2025-12-27) → 4.3.1 (`2026-12-08_21-40_4.3.1-rel_1208_89ae01bdd`, full package). After the update the bootloader is still unlocked (`verifiedbootstate=orange` at boot), and Magisk 30.6 + Zygisk, `boox-ams-fix` v2.0 and `boox-telecom-fix` v1.4 all work.

### 5.1 Things to know first

- **The OTA does not touch devinfo.** The bootloader stays unlocked, and you don't need to relock before updating.
- **Boox's updater reboots right after installing.** There is no window to use Magisk's usual "Install to inactive slot". Either stop that reboot as in 5.3 and patch the new boot before rebooting, or let it reboot into the new system without root and patch afterwards through EDL (5.9).
- **Virtual A/B has no way back.** After the first successful boot of the new system the snapshot is merged and the old slot's system is overwritten, so you can't switch back to the old firmware. The Part 1 backup has no `super`, so it can't downgrade either; back up `super` (large) before updating if you want a way back.
- **Disable old modules that replace system files before updating**: `boox-ams-fix` v1.0 and `boox-telecom-fix` v1.3 or older. Their jars only match firmware 4.1 and may stop the new system from booting:
  ```bash
  adb shell su -c 'touch /data/adb/modules/boox-ams-fix/disable'
  adb shell su -c 'touch /data/adb/modules/boox-telecom-fix/disable'
  ```
  `boox-ams-fix` v2.0 and `boox-telecom-fix` v1.4 can stay enabled; they adapt on the first boot of the new system.
- **Keep the device plugged in with the screen on during the update**: Boox kills background processes when the screen goes off. `adb shell svc power stayon usb` helps; undo it afterwards with `adb shell svc power stayon false`.

### 5.2 Download the update

Settings → More settings → System update → Download. The package lands at `/sdcard/update.upx`.

> ⚠️ Don't touch that file before tapping "Upgrade" (no renaming, no hard links). In testing, the first tap on "Upgrade" failed within seconds with "firmware does not match the model or is damaged", and the updater deleted the package (error code 105, decryption failed); the cause wasn't confirmed. If you want a spare copy, `cp` it somewhere else. If you hit that error, copy the spare back to `/sdcard/update.upx` and start the updater again with:
> ```bash
> adb shell su -c 'am start-foreground-service -n com.onyx.android.onyxotaservice/.OnyxOtaService -a onyx.intent.action.OTA_START --es path /storage/emulated/0/update.upx'
> ```

### 5.3 Stop the automatic reboot

The updater (`com.onyx.android.onyxotaservice`) decrypts `update.upx` to `/data/local/assets/update.zip`, hands it to `update_engine`, and reboots once it's installed. [`ota/otawatch.sh`](ota/otawatch.sh) in this repo force-stops the updater once `update_engine` has opened that zip; `update_engine` keeps installing in the background, and nothing reboots.

```bash
adb push ota/otawatch.sh /data/local/tmp/
adb shell su -c 'setsid nohup sh /data/local/tmp/otawatch.sh >/dev/null 2>&1 </dev/null &'
```

Then tap "Upgrade" on the device. The script logs to `/data/local/tmp/otawatch.log`.

> The script used in testing also kept a hard link to the decrypted zip as a spare copy. This published version leaves that out; the rest is the same.

### 5.4 Wait for the install to finish

```bash
adb shell su -c 'grep -h "successfully applied" /data/misc/update_engine_log/*'
```

When `Update successfully applied, waiting to reboot.` shows up, it's installed. **Don't reboot yet.**

### 5.5 Read the new boot image and check it

The new system goes into the other slot. Check the current one:

```bash
adb shell getprop ro.boot.slot_suffix
# e.g. _a, so the new system is in _b. The commands below use _b
```

```bash
adb shell su -c 'dd if=/dev/block/by-name/boot_b of=/data/local/tmp/boot_new.img'
adb shell su -c 'sha256sum /data/local/tmp/boot_new.img'
adb shell su -c 'grep -h "PartitionInfo new boot" /data/misc/update_engine_log/*'
```

The two sha256 values must match (the log prints upper case; compare ignoring case). Keep this new stock boot on your computer for recovery:

```bash
adb pull /data/local/tmp/boot_new.img boot_b_stock_new.img
```

### 5.6 Patch it with Magisk

Patch from the command line with the Magisk already on the device:

```bash
adb shell su -c 'rm -rf /data/local/tmp/mp && cp -r /data/adb/magisk /data/local/tmp/mp && cd /data/local/tmp/mp && BOOTMODE=true KEEPVERITY=true KEEPFORCEENCRYPT=true RECOVERYMODE=false ./busybox sh boot_patch.sh /data/local/tmp/boot_new.img'
```

The result is `/data/local/tmp/mp/new-boot.img`.

> On 4.3.1 the Magisk app's home screen shows "Ramdisk: No". Root comes from the patched boot and works fine. The app's "Install" flow is untested on 4.3.1, so patch boot from the command line as above.

### 5.7 Write it to the new slot and check

After the OTA, the new slot's boot partition is read-only, and a plain `dd` writes 0 bytes. Make it writable, write, and set it back:

```bash
adb shell su -c 'B=/dev/block/by-name/boot_b; blockdev --setrw $B && dd if=/data/local/tmp/mp/new-boot.img of=$B && blockdev --setro $B'
adb shell su -c 'head -c $(stat -c %s /data/local/tmp/mp/new-boot.img) /dev/block/by-name/boot_b | sha1sum; sha1sum /data/local/tmp/mp/new-boot.img'
```

Continue only if the two sha1 values match.

### 5.8 Reboot

```bash
adb reboot
```

The first boot stops at the lock screen. After you unlock it, `update_engine` marks the update successful and merges the snapshot (tens of seconds). Then check:

```bash
adb shell su -c id                                                  # uid=0(root)
adb shell getprop ro.boot.slot_suffix                               # _b
adb shell su -c 'grep -o "verifiedbootstate=[a-z]*" /proc/cmdline'  # orange
```

Finally delete `boot_new.img`, `mp/` and `otawatch.sh` from `/data/local/tmp`, and `/sdcard/update.upx` if it's still there.

### 5.9 If it already rebooted into the new system

Root is gone for now, but the Magisk app is still installed:

1. Read the new slot's boot in EDL: `python3 edl --loader=palma2pro.bin --memory=ufs r boot_b boot_b_stock_new.img`
2. Push it to the device and patch it with the Magisk app's "Install → Select and Patch a File" (as in 3.2)
3. Flash it back in EDL: `python3 edl --loader=palma2pro.bin --memory=ufs w boot_b magisk_patched.img`, then `python3 edl --loader=palma2pro.bin reset`

This path is untested on 4.3.1.

### 5.10 Recovery

If the patched boot doesn't start, flash the stock boot saved in 5.5 back to the new slot in EDL:

```bash
python3 edl --loader=palma2pro.bin --memory=ufs w boot_b boot_b_stock_new.img
python3 edl --loader=palma2pro.bin reset
```

---

## Recovery

EDL mode is hardcoded in the Qualcomm SoC ROM and is always accessible regardless of software state. As long as you have your backups and the EDL loader, you can always recover.

### Full Recovery to Stock

```bash
adb reboot edl

python3 edl --loader=palma2pro.bin --memory=ufs w abl_a stock_backup/abl_a.img
python3 edl --loader=palma2pro.bin --memory=ufs w abl_b stock_backup/abl_b.img
python3 edl --loader=palma2pro.bin --memory=ufs w boot_a stock_backup/boot_a.img
python3 edl --loader=palma2pro.bin --memory=ufs w boot_b stock_backup/boot_b.img
python3 edl --loader=palma2pro.bin --memory=ufs w vbmeta_a stock_backup/vbmeta_a.img
python3 edl --loader=palma2pro.bin --memory=ufs w vbmeta_b stock_backup/vbmeta_b.img
python3 edl --loader=palma2pro.bin --memory=ufs w devinfo stock_backup/devinfo.img
python3 edl --loader=palma2pro.bin reset
```

### Remove Magisk Module Only

```bash
adb shell su -c 'rm -rf /data/adb/modules/boox-ams-fix'
adb reboot
```

### Disable All Magisk Modules

```bash
adb shell su -c 'magisk --remove-modules'
adb reboot
```

---

## Technical Analysis

The Boox P6 Pro with stock ABL does not initialize USB when entering bootloader mode. This was verified on both macOS and Windows — `fastboot devices` returns empty, and the device does not appear in system USB device listings. Even after flashing FP4 ABL (which enables the OEM unlock toggle), the bootloader USB remains non-functional. The root cause is likely that Boox's ABL customization strips out the standard fastboot USB stack.

### devinfo Partition Structure

```
Offset  Size  Field                       Description
0x00    13    Magic                       "ANDROID-BOOT!" header
0x0D    1     is_unlocked                 0=locked, 1=unlocked
0x0E    1     is_unlock_critical          0=locked, 1=unlocked
0x0F    1     is_charger_screen_enabled   0=disabled, 1=enabled
0x90    1     verity_mode                 Appears to be at 0x90 (value 0x01)
```

This follows the standard Qualcomm devinfo format. Modifying bytes at offset 0x0D and 0x0E is equivalent to `fastboot flashing unlock` + `fastboot flashing unlock_critical`.

### Boox Framework Bug Analysis

Boox added `UpdateWebViewUsedPkgsAction` code at the end of `addPackageDependency()` in `ActivityManagerService` (within `services.jar`). This code tracks which packages are using WebView, likely for e-ink display refresh optimization. The bug is that both the null and non-null code paths for `ProcessRecord` converge to this tracking code, which unconditionally accesses `processRecord.info.packageName` without a null check.

In normal operation, all app processes have entries in PidMap, so `ProcessRecord` is never null. Only Magisk's root daemon process (uid 0, running as `RootServerMain`) is not registered in PidMap, exposing this null-pointer bug.

### DEX Bytecode Patch Details

```
File:     classes.dex (inside services.jar)
Method:   ActivityManagerService.addPackageDependency()
Offset:   0x002b2f14

Original bytecode:
  38 01 33 00    if-eqz v1, +0x33    ; null → jump to Boox WebView code

Patched bytecode:
  38 01 3F 00    if-eqz v1, +0x3F    ; null → jump to return-void

Change:   1 byte (0x33 → 0x3F)
Effect:   Skip Boox WebView tracking when ProcessRecord is null
```

After patching, DEX SHA-1 signature (offset 0x0C, 20 bytes) and Adler32 checksum (offset 0x08, 4 bytes) were recalculated to maintain file integrity.

---

## Known Issues

| Issue | Status | Workaround |
|---|---|---|
| Magisk app stuck at splash screen since firmware 4.1 (still in 4.3.1) | ✅ Fixed | Install `boox-ams-fix` v2.0 |
| Boox's updater reboots right after the OTA, before the new boot can be patched | ✅ Workaround | See Part 5, 5.3 |
| Magisk app shows "Ramdisk: No" on 4.3.1 | ℹ️ Harmless | Patch boot from the command line as in 5.6 |
| Stuck in fastboot after unlocking on firmware 4.2 | ❓ Open | 4.2 is untested by the author, see [#1](https://github.com/dynamicfire/boox-p6pro-root/issues/1) |
| fastboot USB not working | ⚠️ Hardware limitation | Use EDL for all partition operations |

---

## Compatibility

This guide was developed and tested on the Boox P6 Pro (Chinese domestic version): rooted on firmware 4.1.1, then updated over OTA to 4.3.1 keeping root. Firmware 4.2 is untested. It may also work on other Boox devices with the same SM7225 SoC and firmware 4.1, including:

- Boox Palma 2 Pro (confirmed same HWID `0x0013f0e1`)
- Boox Note Air 3C (same Magisk crash bug reported)
- Other SM7225-based Boox devices on firmware 4.1

`boox-ams-fix` v2.0 patches the device's own `services.jar` at install time, so it is no longer tied to one firmware version or model. The old v1.0 shipped a jar that only matches the P6 Pro on firmware 4.1; don't use it on any other device or firmware.

---

## Related Projects

- **[boox-ams-fix](https://github.com/dynamicfire/boox-ams-fix)** — Fix the Magisk app stuck at its splash screen on Boox firmware 4.1 and later (v2.0 patches on the device, works across models and firmware)
- **[boox-telecom-fix](https://github.com/dynamicfire/boox-telecom-fix)** — Unlock phone call and SMS functionality (blocked by software on Chinese domestic version; v1.4 supports 4.3.1)

---

## Credits

- **[Kisuke](https://github.com/Kisuke-CZE/Palma_2_Pro-tips#rooting-palma-2-pro)** — Original Palma 2 Pro root method and EDL loader
- **[bkerler/edl](https://github.com/bkerler/edl)** — Qualcomm EDL tool
- **[topjohnwu/Magisk](https://github.com/topjohnwu/Magisk)** — Root solution
- **[jdkruzr/BooxPalma2RootGuide](https://github.com/jdkruzr/BooxPalma2RootGuide)** — Reference guide

---

This guide is provided for educational and personal use. Use at your own risk. The authors are not responsible for any damage to your device.
