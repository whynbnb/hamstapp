import 'dart:typed_data';

/// One signing certificate embedded in an APK.
class ApkSigner {
  final String sha256;
  final String sha1;
  final String subject;
  final String issuer;
  final String serialNumber;
  final String signatureAlgorithm;

  /// Epoch milliseconds; 0 when unknown.
  final int notBefore;
  final int notAfter;
  final bool selfSigned;

  const ApkSigner({
    this.sha256 = '',
    this.sha1 = '',
    this.subject = '',
    this.issuer = '',
    this.serialNumber = '',
    this.signatureAlgorithm = '',
    this.notBefore = 0,
    this.notAfter = 0,
    this.selfSigned = false,
  });

  factory ApkSigner.fromMap(Map<String, dynamic> m) => ApkSigner(
    sha256: m['sha256'] as String? ?? '',
    sha1: m['sha1'] as String? ?? '',
    subject: m['subject'] as String? ?? '',
    issuer: m['issuer'] as String? ?? '',
    serialNumber: m['serialNumber'] as String? ?? '',
    signatureAlgorithm: m['signatureAlgorithm'] as String? ?? '',
    notBefore: (m['notBefore'] as num?)?.toInt() ?? 0,
    notAfter: (m['notAfter'] as num?)?.toInt() ?? 0,
    selfSigned: m['selfSigned'] as bool? ?? false,
  );
}

class ApkFileEntry {
  const ApkFileEntry(
    this.path,
    this.packedBytes,
    this.unpackedBytes,
    this.method,
  );

  final String path;
  final int packedBytes;
  final int unpackedBytes;
  final int method;

  factory ApkFileEntry.fromList(List<dynamic> row) => ApkFileEntry(
    row[0] as String,
    row[1] as int,
    row[2] as int,
    row[3] as int,
  );
}

class ApkLibrary {
  const ApkLibrary({
    required this.path,
    required this.packedBytes,
    required this.unpackedBytes,
    required this.abi,
    required this.kind,
    required this.format,
    required this.assemblies,
  });

  final String path;
  final int packedBytes;
  final int unpackedBytes;
  final String abi;
  final String kind;
  final String format;
  final List<({String name, int bytes})> assemblies;

  bool get isManagedContainer => switch (kind) {
    'dll' || 'store' || 'index' || 'wrapped' => true,
    _ => false,
  };

  factory ApkLibrary.fromList(List<dynamic> row) => ApkLibrary(
    path: row[0] as String,
    packedBytes: row[1] as int,
    unpackedBytes: row[2] as int,
    abi: row[3] as String,
    kind: row[4] as String,
    format: row[5] as String,
    assemblies: [
      for (final entry in row[6] as List)
        (name: entry[0] as String, bytes: entry[1] as int),
    ],
  );
}

/// Metadata from one APK file, read without installing it.
class ApkAnalysis {
  final String path;
  final String fileName;
  final int size;
  final int modified;
  final String sha256;
  final String md5;
  final bool packageParsed;

  final String packageName;
  final String appName;
  final String versionName;
  final int versionCode;
  final int minSdk;
  final int targetSdk;

  final bool debuggable;
  final bool allowBackup;
  final bool testOnly;
  final bool usesCleartextTraffic;
  final bool extractNativeLibs;

  final List<String> permissions;
  final List<String> features;
  final int activityCount;
  final int serviceCount;
  final int receiverCount;
  final int providerCount;

  /// Components other apps can reach (no permission required by the manifest).
  final int exportedActivities;
  final int exportedServices;
  final int exportedReceivers;
  final int exportedProviders;

  /// The APK declares an accessibility service or a device-admin receiver —
  /// the two bindings that can read the screen or lock the device.
  final bool accessibilityService;
  final bool deviceAdminReceiver;

  /// Total exported components, for the risk summary.
  int get exportedCount =>
      exportedActivities +
      exportedServices +
      exportedReceivers +
      exportedProviders;

  final List<String> abis;
  final int nativeLibCount;
  final int dexCount;
  final int dexBytes;
  final int apkEntryCount;
  final int apkUncompressedBytes;
  final int apkCompressedBytes;
  final bool hasResourcesArsc;
  final bool hasManifest;
  final bool hasV1Signature;
  final bool hasMultipleSigners;
  final bool hasPastSigningCertificates;
  final List<ApkSigner> signers;
  final List<ApkFileEntry>? archiveFiles;
  final int filesOmitted;
  final List<ApkLibrary> libraries;
  final int librariesOmitted;
  final Map<String, List<String>> technologies;
  final bool dexScanLimited;

  final bool installed;
  final int installedVersionCode;
  final String installedVersionName;
  final bool sameSignerAsInstalled;

  final Uint8List? icon;

  const ApkAnalysis({
    required this.path,
    required this.fileName,
    required this.size,
    required this.modified,
    required this.sha256,
    required this.md5,
    this.packageParsed = true,
    required this.packageName,
    required this.appName,
    required this.versionName,
    required this.versionCode,
    required this.minSdk,
    required this.targetSdk,
    required this.debuggable,
    required this.allowBackup,
    required this.testOnly,
    required this.usesCleartextTraffic,
    required this.extractNativeLibs,
    required this.permissions,
    required this.features,
    required this.activityCount,
    required this.serviceCount,
    required this.receiverCount,
    required this.providerCount,
    this.exportedActivities = 0,
    this.exportedServices = 0,
    this.exportedReceivers = 0,
    this.exportedProviders = 0,
    this.accessibilityService = false,
    this.deviceAdminReceiver = false,
    required this.abis,
    required this.nativeLibCount,
    required this.dexCount,
    required this.dexBytes,
    required this.apkEntryCount,
    required this.apkUncompressedBytes,
    required this.apkCompressedBytes,
    required this.hasResourcesArsc,
    required this.hasManifest,
    required this.hasV1Signature,
    required this.hasMultipleSigners,
    required this.hasPastSigningCertificates,
    required this.signers,
    this.archiveFiles,
    this.filesOmitted = 0,
    this.libraries = const [],
    this.librariesOmitted = 0,
    this.technologies = const {},
    this.dexScanLimited = false,
    required this.installed,
    required this.installedVersionCode,
    required this.installedVersionName,
    required this.sameSignerAsInstalled,
    this.icon,
  });

  factory ApkAnalysis.fromMap(Map<String, dynamic> m) {
    List<String> strings(String key) =>
        (m[key] as List?)?.map((e) => '$e').toList(growable: false) ??
        const <String>[];
    int intOf(String key) => (m[key] as num?)?.toInt() ?? 0;
    bool boolOf(String key) => m[key] as bool? ?? false;
    return ApkAnalysis(
      path: m['path'] as String? ?? '',
      fileName: m['fileName'] as String? ?? '',
      size: intOf('size'),
      modified: intOf('modified'),
      sha256: m['sha256'] as String? ?? '',
      md5: m['md5'] as String? ?? '',
      packageParsed: m['packageParsed'] as bool? ?? true,
      packageName: m['packageName'] as String? ?? '',
      appName: m['appName'] as String? ?? '',
      versionName: m['versionName'] as String? ?? '',
      versionCode: intOf('versionCode'),
      minSdk: intOf('minSdk'),
      targetSdk: intOf('targetSdk'),
      debuggable: boolOf('debuggable'),
      allowBackup: boolOf('allowBackup'),
      testOnly: boolOf('testOnly'),
      usesCleartextTraffic: boolOf('usesCleartextTraffic'),
      extractNativeLibs: boolOf('extractNativeLibs'),
      permissions: strings('permissions'),
      features: strings('features'),
      activityCount: intOf('activityCount'),
      serviceCount: intOf('serviceCount'),
      receiverCount: intOf('receiverCount'),
      providerCount: intOf('providerCount'),
      exportedActivities: intOf('exportedActivities'),
      exportedServices: intOf('exportedServices'),
      exportedReceivers: intOf('exportedReceivers'),
      exportedProviders: intOf('exportedProviders'),
      accessibilityService: boolOf('accessibilityService'),
      deviceAdminReceiver: boolOf('deviceAdminReceiver'),
      abis: strings('abis'),
      nativeLibCount: intOf('nativeLibCount'),
      dexCount: intOf('dexCount'),
      dexBytes: intOf('dexBytes'),
      apkEntryCount: intOf('apkEntryCount'),
      apkUncompressedBytes: intOf('apkUncompressedBytes'),
      apkCompressedBytes: intOf('apkCompressedBytes'),
      hasResourcesArsc: boolOf('hasResourcesArsc'),
      hasManifest: boolOf('hasManifest'),
      hasV1Signature: boolOf('hasV1Signature'),
      hasMultipleSigners: boolOf('hasMultipleSigners'),
      hasPastSigningCertificates: boolOf('hasPastSigningCertificates'),
      signers:
          (m['signers'] as List?)
              ?.whereType<Map>()
              .map((e) => ApkSigner.fromMap(e.cast<String, dynamic>()))
              .toList(growable: false) ??
          const <ApkSigner>[],
      archiveFiles: (m['archiveFiles'] as List?)
          ?.whereType<List>()
          .map(ApkFileEntry.fromList)
          .toList(growable: false),
      filesOmitted: intOf('filesOmitted'),
      libraries:
          (m['libraries'] as List?)
              ?.whereType<List>()
              .map(ApkLibrary.fromList)
              .toList(growable: false) ??
          const [],
      librariesOmitted: intOf('librariesOmitted'),
      technologies:
          (m['technologies'] as Map?)?.map(
            (name, evidence) =>
                MapEntry(name as String, (evidence as List).cast<String>()),
          ) ??
          const {},
      dexScanLimited: boolOf('dexScanLimited'),
      installed: boolOf('installed'),
      installedVersionCode: (m['installedVersionCode'] as num?)?.toInt() ?? -1,
      installedVersionName: m['installedVersionName'] as String? ?? '',
      sameSignerAsInstalled: boolOf('sameSignerAsInstalled'),
      icon: m['icon'] as Uint8List?,
    );
  }

  /// True when the APK can replace the installed app (same signer) and is a
  /// newer version — a heuristic for "update vs. reinstall".
  bool get canUpdateInstalled =>
      installed && sameSignerAsInstalled && versionCode > installedVersionCode;

  /// True when the signing certificate differs from the installed one, which
  /// blocks an in-place update.
  bool get conflictsWithInstalled => installed && !sameSignerAsInstalled;
}
