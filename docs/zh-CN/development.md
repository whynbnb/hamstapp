# 安装、构建与开发

## 安装

从 [Releases](https://github.com/whynbnb/hamstapp/releases) 下载最新的
`hamstapp-*-arm64-v8a.apk`，安装到 **arm64-v8a**、**Android 7.0+（API 24）** 的设备上。

部分功能需要额外授权，没有授权也能正常使用其余功能：

- **通知使用权** —— 未读角标。授权后还需在设置里打开「捕获通知」。
- **使用情况访问** —— 逐应用大小、屏幕用时、流量。
- **安装未知应用** —— 从远程源安装。
- **包可见性 / 全部文件访问** —— 完整扫描需要。

## 从源码构建

需要 [Flutter SDK](https://docs.flutter.dev/get-started/install)（Dart 3）与 Android SDK。

```bash
git clone https://github.com/whynbnb/hamstapp.git
cd hamstapp
flutter pub get

# 在已连接的设备上运行
flutter run

# 精简、混淆的 arm64-v8a 发布 APK -> dist/
bash scripts/release.sh
```

`scripts/release.sh` 会依次执行 `pub get`、`analyze`、`test`，然后构建发布 APK（默认
`arm64-v8a`、混淆，并把 Dart 符号另存为 `dist/` 里的 zip），最后打印 APK 大小与 SHA-256。
常用选项：`--abi arm64-v8a|armeabi-v7a|x86_64`、`--no-obfuscate`、`--no-test`、`--no-analyze`、
`--debug`、`--build-name`、`--build-number`、`--output DIR`、`--proxy URL`。完整说明见
`bash scripts/release.sh --help`。

手动分析与测试：

```bash
flutter analyze
flutter test
```

## 技术栈

- **Flutter / Dart 3**：`provider` 管状态，`path_provider` 存本地 JSON，
  `lpinyin` 做搜索，`file_picker` 做导入导出。
- 一个小的 **Kotlin** `MethodChannel` 插件，基于 Android `PackageManager`：
  应用扫描与图标、启动、安装 / 卸载 / 分享、APK 解析与签名、存储与使用统计、权限与 app-ops、
  相机手电筒、FTP（`commons-net`）、SMB（`jcifs-ng`）与振动。
- **WebDAV** 用 Dart 在 HTTP 上实现。
- 原生 Android **桌面小组件**（不启动 Flutter 引擎、不使用后台服务），用轻量的半小时闹钟重绘。

## 目录结构

- `lib/` —— Flutter 应用（页面、组件、状态、推荐算法等工具）。
- `android/` —— Kotlin `MethodChannel` 插件与原生小组件。
- `test/` —— 单元测试与组件测试。
- `docs/` —— 双语文档与截图。
- `scripts/` —— 发布构建脚本。
