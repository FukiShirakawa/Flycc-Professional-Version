# 悦虎工坊 Pro (TigerPods Studio)

专为 **华强北悦虎 1563E Pro3 (`Airoha AB1563E · S82`)** 优先深度适配，并向下兼容悦虎洛达全系主板（`1563E S62`、`1562AE S505/H25`、`1562E S65/S45/S235`、`1571AM S865/S705/S605`、`1561M H20/H230`）的双端原生管理工具（Android `.apk` + iOS `.ipa`）。

---

## 核心功能亮点

### 1. 突破官方 FlyCC 限制：1563E 硬件级 10 段参量均衡器 (PEQ)
- **底层解锁原理**：官方 FlyCC 在 1563E / 1562E 机型上隐藏了自定义调音台，但洛达 AB1563E DSP 硬件原生支持 `RACE 0x0E03 (DSP_REALTIME_PEQ)` 实时双采样率（44.1kHz + 48kHz）双二阶滤波器以及 NVKEY 闪存持久化。
- **全参量自由调节**：10 个独立频段均可自定义 **中心频点 (20Hz–20kHz)**、**增益 (-12dB ~ +12dB)**、**Q 值带宽 (0.30 ~ 10.00)** 与 **滤波器类型 (峰值 Peaking / 低架 Low-Shelf / 高架 High-Shelf)**，内置防削波数字余量 (`Headroom`) 自动补偿。
- **双耳闪存断电记忆**：自动探测耳机固件编译的 PEQ NVKEY 表（`0xF233 -> 0xF234 / 0xF27C..0xF27F` 或 `0xE401 -> 0xE402 / 0xE42C..0xE42F`），通过 `0x0D01` AWS 中继同时写入左右双耳闪存并激活。即使断开软件或换到 iPhone / 电脑听歌，自定义 EQ 依然永久生效。
- **专属曲线与分享**：内置 **「1563E Pro3 原装哈曼校准」**、**「去闷净低频」** 等 12 套精选曲线，支持 `TP1:...` 调音码复制粘贴与 `.json` 导入导出。

### 2. 自制 OTA 固件刷入、SHA-256 包头重算与 4MB 原机固件提取
- **本地自制 `.bin` 双耳同步刷入**：完整实现洛达 `libfota1562`（1563E / 1562 系列 `0x05` 帧 + 位反转 `CRC-8` 页校验 + `0x1C02` 副耳优先 DualCommit）与 `libfota1568`（1571AM MCSync `0x15` 帧），支持 **单包刷双耳** 及 **左右耳 `_L` / `_R` 独立分包自动声道识别 (`0x0CD4` / `0xF2B5`)**。
- **自制固件重算修复 SHA-256 & 改版本号**：当你解包修改了官方底包 `0x100` 之后的分区数据（如替换原装 48kHz 提示音、修改功能策略）后，可在 App 内一键重算前 32 字节 SHA-256 头部摘要并自定义 `TLV 0x0013` 版本号，确保 100% 通过耳机端 `0x1C01` 硬件完整性校验，并可导出新 `.bin`。
- **智能防变砖门禁 + 自制固件开发者模式**：强制拦截跨芯片架构误刷（如严禁将 `AB1571AM` 固件刷入 `AB1563E`），检查双耳电量 >= 25% 且暂存校验 100% 通过后才允许提交重启；开启「自制固件开发者模式」后可放行自定义版本号的同芯片魔改包。
- **一键拉取云飞扬 FlyCC 官方底包**：支持直接拉取 `S82 (1563E Pro3)`、`S62`、`S505`、`S705`、`S865` 等官方原厂 `.bin` 底包，既可导出作为自制固件的基础包，也可直接载入恢复原厂。
- **原机 4MB SPI Flash 只读提取 (`RACE 0x0403`)**：一键无损备份 1563E 的 **ROFS 提示音分区 (624KB @ `0x1A6000`)**、**NVDM/NVKEY 配置区 (44KB @ `0x19B000`)**、**Bootloader (80KB)** 或 **整机 4MB 完整镜像**。

### 3. 与 FlyCC 一致的全功能控制 + 底层 NVKEY 实验室
- **降噪与声学**：降噪 / 自适应 / 关闭 / 通透四模式切换、FlyCC 降噪深度三场景（交通 / 室内 / 冥想）、对话感知、动态自适应降噪、人声通透增强、抗风噪与三档风噪灵敏度。
- **手势与传感器**：左右耳长按压感循环组合、双击/三击操作映射、**左右耳压感灵敏度 (0–100%)**、入耳检测与**左右耳独立入耳灵敏度阈值 (0–100%)**、仅佩戴时响应触控、点头接听/摇头拒接。
- **空间音频、一拖二与低延迟**：空间音频（关闭 / 固定 / 头部追踪）+ 六轴陀螺仪校准与居中同步、双设备一拖二无缝切换 (EMP)、游戏低延迟模式 + 底层 `0xE440` A2DP 毫秒级缓冲区微调、查找耳机高频寻物响铃 (`0x2C01`)。
- **底层实验室**：一键解锁修复 iOS 开盖弹窗 (`Setting 3 + 0xFB00`)、硬件提示音防炸耳音量调节 (`0xE084` 0–15 级)、三层蓝牙名称同步改名 (`0xF203/0xF202/0x3901`)、三码序列号与型号定制 (`0xFB01/0xFB17/0xFB18/0xFB02`)、任意 NVKEY 十六进制读写器（带 `0xE1E5/0xE1C0` 麦克风声学校准保护锁）与实时 `RACE` 抓包控制台。

---

## 技术栈架构

- **Flutter 3 (Dart)**：跨平台 UI、10 段双二阶 PEQ 定点算法、`RACE` / `YFY 0x2100` 协议栈、FOTA 包解析/重算与双耳刷机状态机。
- **Android 原生层 (Kotlin)**：`android/app/src/main/kotlin/.../MainActivity.kt` —— 支持经典蓝牙 `RFCOMM / SPP` (`00000000-0000-0000-0099-aabbccddeeff` + `0x1101`) 与 `BLE GATT` 双栈连接及系统文件读写。
- **iOS 原生层 (Swift)**：`ios/Runner/AppDelegate.swift` —— 基于 `CoreBluetooth` 实现洛达 `BLE GATT RACE` (`5052494D-2DAB-0341-6972-6F6861424C45`) 直连、已连接音频外设反查、MTU 分片可靠写入及 iOS「文件」App 导入导出。

---

## 编译打包说明

### Android `.apk` 编译
```bash
flutter pub get
flutter build apk --release
# 输出路径: build/app/outputs/flutter-apk/app-release.apk
```

### iOS `.ipa` 编译（支持巨魔 TrollStore / 爱思助手 / Sideloadly / AltStore 自签）
- **方式一（GitHub Actions 云端自动构建）**：将本工程推送到 GitHub，`.github/workflows/build_apk_and_ipa.yml` 会自动启动 `macos-latest` Xcode 云端构建器并输出免签名 `TigerPods-Studio-1563E-iOS.ipa` 与 Android `.apk`。
- **方式二（macOS 本地一键脚本）**：在装有 Xcode 的 Mac 上运行：
  ```bash
  ./scripts/build_ipa_macos.sh
  # 输出路径: dist/TigerPods-Studio-1563E-iOS.ipa
  ```
