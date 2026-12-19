<p align="center">
  <img src="assets/app_icon.png" width="128" alt="囤囤 图标" />
</p>

<h1 align="center">囤囤 · Hamstapp</h1>

<p align="center"><b>本地优先的 Android 应用 / APK 管理器，也是一款可完全自定义的启动器。</b></p>

<p align="center">
  <a href="README.md">English</a> ｜ <b>简体中文</b> ｜ <a href="docs/README.md">文档 / Docs</a>
</p>

<p align="center">
  <a href="https://flutter.dev"><img alt="Flutter" src="https://img.shields.io/badge/Flutter-3-02569B?logo=flutter&logoColor=white"></a>
  <a href="https://dart.dev"><img alt="Dart" src="https://img.shields.io/badge/Dart-3-0175C2?logo=dart&logoColor=white"></a>
  <img alt="Platform" src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white">
  <img alt="minSdk" src="https://img.shields.io/badge/minSdk-24-blue">
  <img alt="version" src="https://img.shields.io/badge/version-1.2-orange">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/License-MIT-yellow.svg"></a>
</p>

> Vibe Coding而成（DeepSeek V4.1 Flash 1214 / OpenCode / HITL）

---

**囤囤**（Hamstapp）帮你把手机上装过的东西理清楚：当初为什么装它、拿它做什么、到底常用哪几个 ——
再把这一切变成一款顺手的、可完全自定义的启动器。所有数据都存在本机：没有账号、没有统计、没有上传。

> **名字** —— *Hamstapp* 是 **Hamster**（仓鼠）+ **App**：一只把应用塞满腮帮子的仓鼠，
> 中文叫「囤囤」，字面上就是替你把应用囤起来的仓鼠。

## 📸 截图

<p align="center">
  <img src="docs/zh-tiles.jpg" width="240" alt="磁贴板">
  <img src="docs/zh-apk-detail.jpg" width="240" alt="APK 分析">
  <img src="docs/zh-sync.jpg" width="240" alt="远程 APK 源">
</p>

## ✨ 主要功能

### 🚀 启动器
- **磁贴板**：可缩放磁贴（1×1–6×6）、多页、文件夹、两种外观，以及 30 种实时**信息磁贴**
  （时钟、电量、存储、流量、应用快捷方式、快照、手电筒、便签等）。
- **应用点击方式**：短按启动 · 长按查看信息（默认）或长按启动 · 短按查看信息，全局统一；
  可选双击 / 上滑**磁贴手势**。
- **分类、收藏、最近**：支持网格 / 列表视图、排序与手动排序；最近列表查看期间顺序保持稳定。
- **未读通知角标**（数字 / 红点 / 不显示），支持逐应用手动清除与「全部清除」。
- **全局搜索**、多选、复制页面、锁定布局，以及系统长按菜单应用快捷方式。
- 完整说明：[启动器与桌面小组件](docs/zh-CN/launcher.md)。

### 🖥 桌面小组件
- 原生 Android 小组件（不启动 Flutter 引擎、不使用后台服务）：**按小时推荐应用**、**4×1 磁贴页标签条**、
  **4×2 收藏 / 分类小组件**。
- 点按启动会计数；同一小时内排版保持不变。
- 可隐藏名称、限制 4 / 6 / 8 个、圆角图标、数量不足时的排布方式。
- 完整说明：[启动器与桌面小组件](docs/zh-CN/launcher.md#桌面小组件)。

### 📦 应用管理与网页应用
- 快速搜索与高级搜索、常用筛选、批量整理，应用详情页带存储、权限、签名三张卡片。
- 隐藏应用、自定义图标、整理与体检、变更时间线、真实使用时长与流量、存储体积地图、权限体检与存储管理。
- **网页应用**：按清单识别，独立窗口打开或交给你指定的浏览器。
- 完整说明：[应用管理、权限与网页应用](docs/zh-CN/apps.md)。

### 🌐 远程 APK 源与分析
- 从 **FTP / SMB / WebDAV** 浏览并安装，带下载缓存与版本历史。
- **APK 分析**：哈希、权限、ABI、DEX、v1/v2/v3 签名、技术栈识别与文件体积地图。
- 完整说明：[远程 APK 源与 APK 分析](docs/zh-CN/apk-sources.md)。

### 📈 使用趋势与推荐
- 7 / 30 / 90 天统计，从使用习惯学习按时间段推荐。
- 工作日 / 周末共享模型、特定星期几突出项优先显示，并尽可能用其他时段与稀疏记录填满 8 个位置。
- 完整说明：[使用趋势与推荐](docs/zh-CN/insights.md)。

### 🔒 数据、备份与隐私
- 快照、备份列表、JSON 导出 / 导入（先预览、可合并）、WebDAV 备份与可选的自动快照。
- 默认离线，所有数据与通知角标只留在本机。
- 完整说明：[数据、备份与隐私](docs/zh-CN/backup-and-privacy.md)。

### 🎨 界面
- 浅色 / 深色 / 跟随系统、自定义主题色、中文与 English、五种日期格式与 12/24 小时制。
- 底部栏 / 侧边栏 / 折叠导航；图标包、字体缩放、列表密度、平板双栏与可调触感。
- 完整说明：[界面与个性化](docs/zh-CN/interface.md)。

## 📥 安装

从 [Releases](https://github.com/whynbnb/hamstapp/releases) 下载最新的
`hamstapp-*-arm64-v8a.apk`，安装到 **arm64-v8a**、**Android 7.0+（API 24）** 的设备上。

部分功能需要额外授权：**通知使用权**（未读角标）、**使用情况访问**（逐应用大小、屏幕用时、流量）、
**安装未知应用**（从源安装）以及**包可见性 / 全部文件访问**（完整扫描）。详见
[安装、构建与开发](docs/zh-CN/development.md#安装)。

## 🛠 从源码构建

需要 [Flutter SDK](https://docs.flutter.dev/get-started/install)（Dart 3）与 Android SDK。

```bash
git clone https://github.com/whynbnb/hamstapp.git
cd hamstapp
flutter pub get

flutter run                  # 在已连接的设备上运行
bash scripts/release.sh      # 精简、混淆的 arm64-v8a 发布 APK -> dist/
```

更多选项与技术栈见[安装、构建与开发](docs/zh-CN/development.md)。

## 🚫 有意不做

- **冻结 / 停用应用** —— 要 Shizuku、root 或设备所有者权限。
- **自启动 / 后台管理** —— 各家 ROM 组件私有，支持它就得硬编码厂商。
- **耗电排行** —— `BatteryStats` 只有系统级权限可读。
- **天气等云数据** —— 需要联网和定位，与默认离线冲突。
- **云账号 / 同步服务** —— 没有账号、没有统计、没有我们的服务器。

## 📝 更新记录

完整内容见[更新记录](docs/zh-CN/changelog.md)。

- **1.2** —— 统一应用点击方式、未读通知手动清除、推荐算法整体优化（补位、工作日 / 周末共享模型、
  特定星期几突出项）、启动与内存优化、桌面小组件、磁贴手势、隐藏应用与自定义图标、网页应用改进、
  设置原子保存以及完整双语文档。
- **1.1** —— 权限体检、应用详情三卡片、存储管理、30 种信息磁贴、网页入口、长按快捷方式、日期时间设置。
- **1.0** —— 首个版本。

## 📄 许可证

基于 [MIT 许可证](LICENSE) 开源。

Copyright (c) 2026 0x574859
