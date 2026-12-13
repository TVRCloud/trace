/// The newest app release, as `GET /api/app/update` reports it (`latest`).
class AppRelease {
  const AppRelease({
    required this.version,
    required this.build,
    this.url = '',
    this.notes = '',
    this.publishedAt,
    this.sizeBytes,
    this.sha256,
  });

  factory AppRelease.fromJson(Map<String, dynamic> j) => AppRelease(
    version: '${j['version']}',
    build: (j['build'] as num).toInt(),
    notes: (j['notes'] as String?)?.trim() ?? '',
    publishedAt: DateTime.tryParse('${j['publishedAt']}'),
    url: (j['url'] as String?) ?? '',
    sizeBytes: switch (j['size']) {
      final num n when n > 0 => n.toInt(),
      _ => null,
    },
    sha256: (j['sha256'] as String?)?.toLowerCase(),
  );

  /// "1.1.0".
  final String version;

  /// Android's versionCode, the number after "+".
  final int build;

  /// Direct public download address of the APK (a github.com release asset).
  final String url;
  final String notes;
  final DateTime? publishedAt;
  final int? sizeBytes;

  /// Lower-case hex SHA-256 of the APK, when GitHub reports it (null: the update is refused, never installed unverified).
  final String? sha256;
}

/// The build number in "1.0.0+10" (0 when there is none).
int buildOf(String version) => int.tryParse(version.split('+').skip(1).firstOrNull ?? '') ?? 0;

/// "24.3 MB".
String formatBytes(int bytes) {
  const mb = 1024 * 1024;
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}
