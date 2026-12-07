import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../l10n/app_strings.dart';
import '../models/apk_analysis.dart';
import '../services/native_apps.dart';
import '../state/app_state.dart';
import '../utils/apk_risk.dart';
import '../utils/format.dart';
import '../utils/install_helper.dart';
import '../widgets/app_icon.dart';
import 'apk_file_usage_screen.dart';
import 'apk_libraries_screen.dart';

/// Deep APK inspector: open or drop an APK file and see its manifest, signing
/// certificates, permissions, native libs and file hashes — without installing.
class ApkAnalyzerScreen extends StatefulWidget {
  const ApkAnalyzerScreen({super.key, this.initialPath});

  /// When set, the file is analyzed immediately on open (e.g. a cached APK).
  final String? initialPath;

  @override
  State<ApkAnalyzerScreen> createState() => _ApkAnalyzerScreenState();
}

class _ApkAnalyzerScreenState extends State<ApkAnalyzerScreen> {
  ApkAnalysis? _analysis;
  String? _error;
  bool _loading = false;
  bool _dragging = false;
  int _analysisRequest = 0;
  StreamSubscription<String>? _dropSub;
  StreamSubscription<bool>? _dragSub;

  @override
  void initState() {
    super.initState();
    NativeApps.startListening();
    if (!_fixed) {
      _dropSub = NativeApps.droppedApks.listen(_analyze);
      _dragSub = NativeApps.apkDragging.listen((v) {
        if (mounted) setState(() => _dragging = v);
      });
    }
    final p = widget.initialPath;
    if (p != null && p.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _analyze(p));
    }
  }

  @override
  void dispose() {
    _dropSub?.cancel();
    _dragSub?.cancel();
    super.dispose();
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pick() async {
    try {
      final picked = await FilePicker.pickFile(
        dialogTitle: context.strings.t('选择 APK 文件'),
        type: FileType.any,
      );
      if (picked == null) return;
      final path = await _localPathOf(picked);
      if (path == null) {
        if (mounted) _snack(context.strings.t('无法读取所选文件'));
        return;
      }
      await _analyze(path);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<String?> _localPathOf(PlatformFile picked) async {
    final path = picked.path;
    if (path != null && path.isNotEmpty) return path;
    final dir = await getTemporaryDirectory();
    final file = File(
      '${dir.path}/analyze_${DateTime.now().microsecondsSinceEpoch}.apk',
    );
    final output = file.openWrite();
    try {
      await output.addStream(picked.readAsByteStream());
      await output.flush();
    } finally {
      await output.close();
    }
    return file.path;
  }

  Future<void> _analyze(String path) async {
    if (!mounted) return;
    final request = ++_analysisRequest;
    setState(() {
      _loading = true;
      _error = null;
      _analysis = null;
    });
    try {
      final result = await NativeApps.analyzeApk(path, detailed: true);
      if (!mounted || request != _analysisRequest) return;
      setState(() {
        _analysis = result;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || request != _analysisRequest) return;
      setState(() {
        _error = e is PlatformException ? (e.message ?? e.code) : '$e';
        _loading = false;
      });
    }
  }

  Future<void> _install() async {
    final path = _analysis?.path;
    if (path == null || path.isEmpty) return;
    final s = context.strings;
    final outcome = await installLocalApk(path);
    if (!mounted) return;
    switch (outcome) {
      case InstallOutcome.handedOff:
        _snack(s.t('已交给系统安装器'));
      case InstallOutcome.permissionNeeded:
        _snack(s.t('请先允许「安装未知应用」，然后重试'));
      case InstallOutcome.failed:
        _snack(s.t('无法调起系统安装器'));
    }
  }

  Future<void> _share() async {
    final a = _analysis;
    if (a == null) return;
    final ok = await NativeApps.shareApk(a.path, name: a.appName);
    if (!ok && mounted) _snack(context.strings.t('导出失败，可能无法读取该应用的 APK'));
  }

  /// True when the screen was opened for one specific file (an installed app
  /// or a cached APK): it then only inspects that file and offers no way to
  /// open another one.
  bool get _fixed => (widget.initialPath?.isNotEmpty ?? false);

  Future<void> _retry() async {
    if (_fixed) {
      await _analyze(widget.initialPath!);
    } else {
      await _pick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final a = _analysis;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          s.t('APK 分析'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (a != null)
            IconButton(
              tooltip: s.t('分享'),
              icon: const Icon(Icons.ios_share),
              onPressed: _share,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (!_fixed)
            _DropZone(dragging: _dragging, hasResult: a != null, onPick: _pick),
          if (_loading) ...[
            SizedBox(height: _fixed ? 48 : 32),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 12),
            Center(child: Text(s.t('正在分析…'))),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            _ErrorCard(
              message: s.t('分析失败：{error}', {'error': _error}),
              onRetry: a == null ? _retry : null,
            ),
          ],
          if (a != null && !_loading) ...[
            const SizedBox(height: 16),
            if (a.packageParsed) ...[
              _Header(a: a),
              const SizedBox(height: 12),
              _RiskCard(a: a),
              const SizedBox(height: 12),
              _InstallBanner(a: a, onInstall: _install),
              const SizedBox(height: 12),
            ] else
              _ErrorCard(message: s.t('Android 未能解析该 APK 的应用信息，仅显示文件分析。')),
            _FileCard(a: a),
            _StructureCard(a: a),
            _TechnologyCard(a: a),
            if (a.packageParsed) ...[
              _BasicCard(a: a),
              _ComponentCard(a: a),
              _SignatureCard(a: a),
              _ListCard(
                title: s.t('权限'),
                icon: Icons.key_outlined,
                values: a.permissions,
                emptyText: s.t('未声明任何权限'),
              ),
              _ListCard(
                title: s.t('功能特性'),
                icon: Icons.extension_outlined,
                values: a.features,
                emptyText: s.t('未声明 uses-feature'),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- widgets

class _DropZone extends StatelessWidget {
  const _DropZone({
    required this.dragging,
    required this.hasResult,
    required this.onPick,
  });
  final bool dragging;
  final bool hasResult;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onPick,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: hasResult ? 76 : 168,
        decoration: BoxDecoration(
          color: dragging
              ? scheme.primaryContainer.withValues(alpha: 0.6)
              : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: dragging ? scheme.primary : scheme.outlineVariant,
            width: dragging ? 2 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              dragging ? Icons.file_download : Icons.upload_file_outlined,
              size: hasResult ? 28 : 44,
              color: scheme.primary,
            ),
            const SizedBox(height: 8),
            Text(
              dragging
                  ? s.t('松开以分析')
                  : (hasResult ? s.t('选择另一个 APK') : s.t('将 APK 拖到这里，或点击选择')),
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
            if (!hasResult) ...[
              const SizedBox(height: 4),
              Text(
                s.t('支持选择本机文件，或从文件管理器拖入'),
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: scheme.error),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(context.strings.t('重试')),
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.a});
  final ApkAnalysis a;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(
          packageName: a.packageName,
          label: a.appName,
          bytes: a.icon,
          size: 60,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                a.appName.isEmpty ? a.packageName : a.appName,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                a.packageName,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 4),
              Text(
                context.strings.t('版本：{version}（{code}）', {
                  'version': a.versionName.isEmpty ? '—' : a.versionName,
                  'code': a.versionCode,
                }),
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InstallBanner extends StatelessWidget {
  const _InstallBanner({required this.a, required this.onInstall});
  final ApkAnalysis a;
  final VoidCallback onInstall;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final scheme = Theme.of(context).colorScheme;
    late final Color color;
    late final IconData icon;
    late final String text;
    if (!a.installed) {
      color = scheme.primary;
      icon = Icons.check_circle_outline;
      text = s.t('未安装该应用');
    } else if (a.conflictsWithInstalled) {
      color = scheme.error;
      icon = Icons.gpp_maybe_outlined;
      text = s.t('签名与已安装版本不一致，无法覆盖安装');
    } else {
      color = Colors.green;
      icon = Icons.verified_outlined;
      text = a.canUpdateInstalled ? s.t('签名一致，可覆盖安装（升级）') : s.t('签名与已安装版本一致');
    }
    final installedInfo = a.installed
        ? s.t('已安装版本：{version}（{code}）', {
            'version': a.installedVersionName.isEmpty
                ? '—'
                : a.installedVersionName,
            'code': a.installedVersionCode,
          })
        : null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
                if (installedInfo != null)
                  Text(installedInfo, style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.title,
    required this.icon,
    required this.children,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Material(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: scheme.primary),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _KV extends StatelessWidget {
  const _KV({
    required this.label,
    required this.value,
    this.mono = false,
    this.copyable = false,
  });
  final String label;
  final String value;
  final bool mono;
  final bool copyable;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13,
      fontFamily: mono ? 'monospace' : null,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 104,
            child: Text(
              label,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
          ),
          Expanded(
            child: copyable
                ? SelectableText(value.isEmpty ? '—' : value, style: style)
                : Text(value.isEmpty ? '—' : value, style: style),
          ),
          if (copyable && value.isNotEmpty)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(content: Text(context.strings.t('已复制'))),
                  );
              },
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.copy, size: 15, color: Colors.grey.shade500),
              ),
            ),
        ],
      ),
    );
  }
}

class _BoolRow extends StatelessWidget {
  const _BoolRow(this.label, this.value);
  final String label;
  final bool value;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return _KV(label: label, value: value ? s.t('是') : s.t('否'));
  }
}

class _FileCard extends StatelessWidget {
  const _FileCard({required this.a});
  final ApkAnalysis a;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return _Card(
      title: s.t('文件'),
      icon: Icons.insert_drive_file_outlined,
      children: [
        _KV(label: s.t('文件名'), value: a.fileName),
        _KV(label: s.t('大小'), value: Fmt.size(a.size)),
        _KV(label: s.t('修改时间'), value: Fmt.dateTime(a.modified)),
        _KV(label: 'SHA-256', value: a.sha256, mono: true, copyable: true),
        _KV(label: 'MD5', value: a.md5, mono: true, copyable: true),
      ],
    );
  }
}

class _BasicCard extends StatelessWidget {
  const _BasicCard({required this.a});
  final ApkAnalysis a;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return _Card(
      title: s.t('基本信息'),
      icon: Icons.info_outline,
      children: [
        _KV(label: s.t('版本名'), value: a.versionName),
        _KV(label: s.t('版本号'), value: '${a.versionCode}'),
        _KV(label: s.t('最低 SDK'), value: '${a.minSdk}'),
        _KV(label: s.t('目标 SDK'), value: '${a.targetSdk}'),
        _BoolRow(s.t('可调试'), a.debuggable),
        _BoolRow(s.t('允许备份'), a.allowBackup),
        _BoolRow(s.t('仅测试'), a.testOnly),
        _BoolRow(s.t('允许明文流量'), a.usesCleartextTraffic),
        _BoolRow(s.t('解压原生库'), a.extractNativeLibs),
      ],
    );
  }
}

class _ComponentCard extends StatelessWidget {
  const _ComponentCard({required this.a});
  final ApkAnalysis a;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return _Card(
      title: s.t('组件'),
      icon: Icons.widgets_outlined,
      children: [
        _KV(label: s.t('活动'), value: '${a.activityCount}'),
        _KV(label: s.t('服务'), value: '${a.serviceCount}'),
        _KV(label: s.t('广播接收器'), value: '${a.receiverCount}'),
        _KV(label: s.t('内容提供者'), value: '${a.providerCount}'),
      ],
    );
  }
}

class _SignatureCard extends StatelessWidget {
  const _SignatureCard({required this.a});
  final ApkAnalysis a;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return _Card(
      title: s.t('签名与证书'),
      icon: Icons.verified_user_outlined,
      children: [
        _BoolRow(s.t('V1 签名'), a.hasV1Signature),
        _KV(label: s.t('证书数量'), value: '${a.signers.length}'),
        _BoolRow(s.t('多重签名'), a.hasMultipleSigners),
        _BoolRow(s.t('签名轮换'), a.hasPastSigningCertificates),
        if (a.signers.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              s.t('未找到签名证书（可能是未签名或解析失败）'),
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
          ),
        for (var i = 0; i < a.signers.length; i++) ...[
          const Divider(height: 18),
          Text(
            s.t('证书 {n}', {'n': i + 1}),
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          _KV(label: s.t('证书主体'), value: a.signers[i].subject),
          _KV(label: s.t('颁发者'), value: a.signers[i].issuer),
          _KV(label: s.t('序列号'), value: a.signers[i].serialNumber, mono: true),
          _KV(label: s.t('签名算法'), value: a.signers[i].signatureAlgorithm),
          _BoolRow(s.t('自签名'), a.signers[i].selfSigned),
          _KV(
            label: s.t('有效期'),
            value: s.t('{from} ~ {to}', {
              'from': Fmt.dateTime(a.signers[i].notBefore),
              'to': Fmt.dateTime(a.signers[i].notAfter),
            }),
          ),
          _KV(
            label: 'SHA-256',
            value: a.signers[i].sha256,
            mono: true,
            copyable: true,
          ),
          _KV(
            label: 'SHA-1',
            value: a.signers[i].sha1,
            mono: true,
            copyable: true,
          ),
        ],
      ],
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.title,
    required this.icon,
    required this.values,
    required this.emptyText,
  });
  final String title;
  final IconData icon;
  final List<String> values;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _Card(
      title: values.isEmpty ? title : '$title（${values.length}）',
      icon: icon,
      children: [
        if (values.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              emptyText,
              style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final v in values)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(
                        alpha: 0.7,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(v, style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _StructureCard extends StatelessWidget {
  const _StructureCard({required this.a});
  final ApkAnalysis a;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return _Card(
      title: s.t('原生库与文件结构'),
      icon: Icons.account_tree_outlined,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.dashboard_outlined),
          title: Text(s.t('APK 文件占用')),
          subtitle: Text(
            s.t(a.archiveFiles == null ? '无法读取 APK 文件结构' : '体积地图、最大文件与压缩明细'),
          ),
          trailing: a.archiveFiles == null
              ? null
              : const Icon(Icons.chevron_right),
          onTap: a.archiveFiles == null
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ApkFileUsageScreen(analysis: a),
                  ),
                ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.integration_instructions_outlined),
          title: Text(s.t('DLL 与原生库')),
          subtitle: a.archiveFiles == null
              ? null
              : Text(
                  s.t('{dll} 项 DLL / .NET · {native} 项原生库 / AOT', {
                    'dll': a.libraries
                        .where((entry) => entry.isManagedContainer)
                        .length,
                    'native': a.libraries
                        .where((entry) => !entry.isManagedContainer)
                        .length,
                  }),
                ),
          trailing: a.archiveFiles == null
              ? null
              : const Icon(Icons.chevron_right),
          onTap: a.archiveFiles == null
              ? null
              : () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => ApkLibrariesScreen(analysis: a),
                  ),
                ),
        ),
        _KV(
          label: s.t('原生库 ABI'),
          value: a.abis.isEmpty ? '—' : a.abis.join(', '),
        ),
        _KV(label: s.t('原生库数量'), value: '${a.nativeLibCount}'),
        _KV(label: s.t('DEX 文件'), value: '${a.dexCount}'),
        _KV(label: s.t('DEX 大小'), value: Fmt.size(a.dexBytes)),
        _KV(label: s.t('压缩包条目'), value: '${a.apkEntryCount}'),
        _KV(label: s.t('解压后大小'), value: Fmt.size(a.apkUncompressedBytes)),
        _BoolRow(s.t('包含 resources.arsc'), a.hasResourcesArsc),
        _BoolRow(s.t('包含 AndroidManifest'), a.hasManifest),
      ],
    );
  }
}

class _TechnologyCard extends StatelessWidget {
  const _TechnologyCard({required this.a});
  final ApkAnalysis a;

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    return _Card(
      title: s.t('开发技术'),
      icon: Icons.code,
      children: [
        Text(
          s.t(
            a.archiveFiles == null
                ? '无法读取 APK 文件结构'
                : '根据包内文件和 DEX 类名推测，可能包含第三方依赖。',
          ),
        ),
        if (a.archiveFiles != null && a.technologies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(s.t('未匹配到已知开发技术')),
          ),
        for (final technology in a.technologies.entries)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            title: Text(technology.key),
            children: [
              for (final evidence in technology.value)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: SelectableText(
                    evidence,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        if (a.dexScanLimited) Text(s.t('部分 DEX 超出读取范围或格式不受支持。')),
      ],
    );
  }
}

/// The red-flag check for one APK: manifest-level warnings plus a comparison
/// against installed apps with a similar name, which is what catches a
/// repackaged "same app, someone else's certificate".
class _RiskCard extends StatefulWidget {
  const _RiskCard({required this.a});
  final ApkAnalysis a;

  @override
  State<_RiskCard> createState() => _RiskCardState();
}

class _RiskCardState extends State<_RiskCard> {
  /// Resolved lazily, because each candidate costs a native lookup.
  List<SpoofMatch> _matches = const <SpoofMatch>[];
  bool _checking = false;
  bool _expanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkSpoofing());
  }

  @override
  void didUpdateWidget(_RiskCard old) {
    super.didUpdateWidget(old);
    if (old.a.path != widget.a.path) {
      _matches = const <SpoofMatch>[];
      _checkSpoofing();
    }
  }

  /// The installed list is only available when this screen runs inside the app
  /// (a standalone analyzer, as in the tests, simply has nothing to compare).
  List<InstalledAppRef> _installedRefs() {
    try {
      final state = context.read<AppState>();
      return [
        for (final app in state.apps)
          InstalledAppRef(
            packageName: app.packageName,
            name: state.displayNameFor(app.packageName),
          ),
      ];
    } on ProviderNotFoundException {
      return const <InstalledAppRef>[];
    }
  }

  Future<void> _checkSpoofing() async {
    if (!mounted) return;
    final installed = _installedRefs();
    final candidates = spoofCandidates(widget.a, installed);
    if (candidates.isEmpty) {
      if (mounted) setState(() => _matches = const <SpoofMatch>[]);
      return;
    }
    setState(() => _checking = true);
    final signatures = <String, String>{};
    for (final c in candidates) {
      final info = await NativeApps.appSignature(c.packageName);
      signatures[c.packageName] = info?.sha256 ?? '';
    }
    if (!mounted) return;
    setState(() {
      _matches = spoofMatches(
        candidates,
        [
          for (final app in installed)
            InstalledAppRef(
              packageName: app.packageName,
              name: app.name,
              signature: signatures[app.packageName] ?? '',
            ),
        ],
        apkSignature: widget.a.signers.isEmpty
            ? ''
            : widget.a.signers.first.sha256,
      );
      _checking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.strings;
    final installed = _installedRefs();
    final report = assessApk(widget.a, installed: installed);
    // A same-name app signed by someone else is the strongest signal there is,
    // so it lifts the whole report to high.
    final spoofed = _matches.any(
      (m) => m.verdict == SpoofVerdict.differentSigner,
    );
    final level = spoofed ? RiskLevel.high : report.level;

    final dark = Theme.of(context).brightness == Brightness.dark;
    final warning = dark ? Colors.orange.shade300 : Colors.orange.shade800;
    final (color, label, icon) = switch (level) {
      RiskLevel.high => (
        Theme.of(context).colorScheme.error,
        s.t('高风险'),
        Icons.dangerous_outlined,
      ),
      RiskLevel.medium => (warning, s.t('中风险'), Icons.warning_amber),
      RiskLevel.low => (
        Colors.green.shade700,
        s.t('低风险'),
        Icons.verified_outlined,
      ),
    };

    final visible = _expanded
        ? report.findings
        : report.findings.take(3).toList();

    return Card(
      elevation: 0,
      color: color.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 8),
                Text(
                  s.t('风险体检'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            if (report.clean && _matches.isEmpty) ...[
              const SizedBox(height: 6),
              Text(
                s.t('没有发现明显的红旗。这不等于「安全」，只说明清单里没有可以明确指出的问题。'),
                style: const TextStyle(fontSize: 12.5, height: 1.35),
              ),
            ],
            for (final finding in visible) ...[
              const SizedBox(height: 8),
              _finding(context, finding),
            ],
            if (report.findings.length > 3)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  child: Text(
                    _expanded
                        ? s.t('收起')
                        : s.t('还有 {n} 条', {'n': report.findings.length - 3}),
                  ),
                ),
              ),
            if (_checking) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    s.t('正在与已安装应用比对…'),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
              ),
            ],
            for (final match in _matches) ...[
              const SizedBox(height: 8),
              _spoof(context, match),
            ],
          ],
        ),
      ),
    );
  }

  Widget _finding(BuildContext context, RiskFinding finding) {
    final scheme = Theme.of(context).colorScheme;
    final color = switch (finding.level) {
      RiskLevel.high => scheme.error,
      RiskLevel.medium =>
        Theme.of(context).brightness == Brightness.dark
            ? Colors.orange.shade300
            : Colors.orange.shade800,
      RiskLevel.low => scheme.onSurfaceVariant,
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Icon(Icons.circle, size: 8, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.strings.t(finding.label),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              Text(
                context.strings.t(finding.detail),
                style: const TextStyle(fontSize: 12.5, height: 1.35),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _spoof(BuildContext context, SpoofMatch match) {
    final s = context.strings;
    final scheme = Theme.of(context).colorScheme;
    final (color, text) = switch (match.verdict) {
      SpoofVerdict.differentSigner => (
        scheme.error,
        s.t('签名与它不同：很可能被重新打包过，不要装。'),
      ),
      SpoofVerdict.sameSigner => (
        Colors.green.shade700,
        s.t('与它是同一个签名，应该是同一个开发者发布的另一个应用。'),
      ),
      SpoofVerdict.unknown => (
        scheme.onSurfaceVariant,
        s.t('无法比对签名（系统没有给出证书）。'),
      ),
    };
    final reason = match.candidate.reason == 'sameName'
        ? s.t('同名不同包')
        : s.t('包名只差 {n} 个字符', {'n': match.candidate.packageDistance});
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.content_copy_outlined, size: 15, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  s.t('已安装应用：{name}', {'name': match.candidate.name}),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(reason, style: TextStyle(fontSize: 11.5, color: color)),
            ],
          ),
          const SizedBox(height: 2),
          SelectableText(
            match.candidate.packageName,
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 4),
          Text(
            text,
            style: TextStyle(fontSize: 12.5, height: 1.35, color: color),
          ),
        ],
      ),
    );
  }
}
