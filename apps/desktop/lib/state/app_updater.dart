import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';

/// Current desktop client semantic version (kept in sync with pubspec.yaml).
const String kDesktopAppVersion = '0.3.1';

/// Official origin hosting `/downloads/latest.json` and installer packages.
const String kOfficialSiteOrigin = 'https://echotodo.pdurl.cn';

class ReleaseManifest {
  final String version;
  final String sha;
  final String releasedAt;
  final String setupUrl;
  final String setupSize;
  final bool setupReady;
  final String portableUrl;
  final String portableSize;

  const ReleaseManifest({
    required this.version,
    this.sha = '',
    this.releasedAt = '',
    required this.setupUrl,
    this.setupSize = '',
    this.setupReady = true,
    this.portableUrl = '',
    this.portableSize = '',
  });

  String get normalizedVersion => normalizeVersionString(version);

  String resolveDownloadUrl({required bool preferSetup}) {
    final raw = (preferSetup && setupReady && setupUrl.isNotEmpty)
        ? setupUrl
        : (portableUrl.isNotEmpty ? portableUrl : setupUrl);
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    final cleanOrigin = kOfficialSiteOrigin.endsWith('/')
        ? kOfficialSiteOrigin.substring(0, kOfficialSiteOrigin.length - 1)
        : kOfficialSiteOrigin;
    final cleanPath = raw.startsWith('/') ? raw : '/$raw';
    return '$cleanOrigin$cleanPath';
  }

  factory ReleaseManifest.fromJson(Map<String, dynamic> json) {
    final rawVersion = (json['version'] as String? ?? '').trim();
    if (rawVersion.isEmpty) {
      throw const FormatException('Missing version field in latest.json');
    }
    return ReleaseManifest(
      version: rawVersion,
      sha: (json['sha'] as String? ?? '').trim(),
      releasedAt: (json['releasedAt'] as String? ?? '').trim(),
      setupUrl: (json['setupUrl'] as String? ?? '').trim(),
      setupSize: (json['setupSize'] as String? ?? '').trim(),
      setupReady: json['setupReady'] as bool? ?? true,
      portableUrl: (json['portableUrl'] as String? ?? '').trim(),
      portableSize: (json['portableSize'] as String? ?? '').trim(),
    );
  }
}

String normalizeVersionString(String raw) {
  var text = raw.trim();
  if (text.startsWith('v') || text.startsWith('V')) {
    text = text.substring(1);
  }
  final plusIdx = text.indexOf('+');
  if (plusIdx >= 0) {
    text = text.substring(0, plusIdx);
  }
  final dashIdx = text.indexOf('-');
  if (dashIdx >= 0) {
    text = text.substring(0, dashIdx);
  }
  return text.trim();
}

/// Returns `> 0` if [candidate] is newer than [current], `0` if equal, `< 0` if older.
int compareAppVersions(String current, String candidate) {
  List<int> parseParts(String input) {
    final clean = normalizeVersionString(input);
    if (clean.isEmpty) return const [0];
    return clean
        .split('.')
        .map((seg) => int.tryParse(seg.trim()) ?? 0)
        .toList(growable: false);
  }

  final a = parseParts(current);
  final b = parseParts(candidate);
  final len = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < len; i++) {
    final av = i < a.length ? a[i] : 0;
    final bv = i < b.length ? b[i] : 0;
    if (bv != av) return bv.compareTo(av);
  }
  return 0;
}

typedef ManifestFetcher = Future<String> Function(Uri uri);
typedef FileDownloader = Future<File> Function(
  Uri uri,
  File destination,
  void Function(int received, int total) onProgress,
);
typedef InstallerLauncher = Future<bool> Function(File installerFile);

enum UpdateStatus {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  readyToInstall,
  error,
}

class AppUpdateController extends ChangeNotifier {
  final String currentVersion;
  final Uri manifestUri;
  final Directory? downloadDirectory;
  final ManifestFetcher _fetchManifest;
  final FileDownloader _downloadFile;
  final InstallerLauncher? _launchInstaller;

  UpdateStatus status = UpdateStatus.idle;
  ReleaseManifest? latest;
  double downloadProgress = 0.0;
  File? downloadedFile;
  String? errorMessage;
  bool bannerDismissed = false;
  bool _disposed = false;

  AppUpdateController({
    this.currentVersion = kDesktopAppVersion,
    Uri? manifestUri,
    this.downloadDirectory,
    ManifestFetcher? fetchManifest,
    FileDownloader? downloadFile,
    InstallerLauncher? launchInstaller,
  }) : manifestUri =
           manifestUri ??
           Uri.parse('$kOfficialSiteOrigin/downloads/latest.json'),
       _fetchManifest = fetchManifest ?? _defaultFetchManifest,
       _downloadFile = downloadFile ?? _defaultDownloadFile,
       _launchInstaller = launchInstaller;

  bool get hasUpdate =>
      latest != null &&
      compareAppVersions(currentVersion, latest!.version) > 0;

  bool get shouldShowBanner =>
      !bannerDismissed &&
      hasUpdate &&
      (status == UpdateStatus.available ||
          status == UpdateStatus.downloading ||
          status == UpdateStatus.readyToInstall);

  void dismissBanner() {
    if (bannerDismissed) return;
    bannerDismissed = true;
    _notify();
  }

  Future<void> checkForUpdates({bool silent = false}) async {
    if (status == UpdateStatus.checking || status == UpdateStatus.downloading) {
      return;
    }
    if (!silent) {
      status = UpdateStatus.checking;
      errorMessage = null;
      _notify();
    }

    try {
      final body = await _fetchManifest(manifestUri);
      final cleaned = body.startsWith('\uFEFF') ? body.substring(1) : body;
      final decoded = jsonDecode(cleaned);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Invalid latest.json format');
      }
      final manifest = ReleaseManifest.fromJson(decoded);
      latest = manifest;
      errorMessage = null;
      if (compareAppVersions(currentVersion, manifest.version) > 0) {
        status = downloadedFile != null
            ? UpdateStatus.readyToInstall
            : UpdateStatus.available;
        if (!silent) {
          bannerDismissed = false;
        }
      } else {
        status = UpdateStatus.upToDate;
      }
    } catch (e) {
      if (silent) {
        // Never disturb offline or guest users during background startup check.
        if (status == UpdateStatus.checking) {
          status = UpdateStatus.idle;
        }
      } else {
        status = UpdateStatus.error;
        errorMessage = e is FormatException ? e.message : e.toString();
      }
    }
    _notify();
  }

  Future<File?> downloadUpdate() async {
    final target = latest;
    if (target == null || status == UpdateStatus.downloading) return null;

    final url = target.resolveDownloadUrl(preferSetup: true);
    if (url.isEmpty) return null;

    status = UpdateStatus.downloading;
    downloadProgress = 0.0;
    errorMessage = null;
    _notify();

    try {
      final baseDir = downloadDirectory ?? Directory.systemTemp;
      final subDir = Directory.fromUri(
        baseDir.uri.resolve('echotodo-updates/'),
      );
      await subDir.create(recursive: true);
      final isZip = url.toLowerCase().endsWith('.zip');
      final ext = isZip ? 'zip' : 'exe';
      final fileName = 'EchoTodo-Update-${target.normalizedVersion}.$ext';
      final dest = File.fromUri(subDir.uri.resolve(fileName));

      final saved = await _downloadFile(Uri.parse(url), dest, (received, total) {
        if (total > 0) {
          downloadProgress = (received / total).clamp(0.0, 1.0);
          _notify();
        }
      });

      downloadedFile = saved;
      downloadProgress = 1.0;
      status = UpdateStatus.readyToInstall;
      _notify();
      return saved;
    } catch (e) {
      status = UpdateStatus.error;
      errorMessage = e.toString();
      _notify();
      return null;
    }
  }

  Future<bool> launchDownloadedUpdate() async {
    var file = downloadedFile;
    file ??= await downloadUpdate();
    if (file == null || !await file.exists()) return false;

    final customLauncher = _launchInstaller;
    if (customLauncher != null) {
      return customLauncher(file);
    }

    if (!kIsWeb && Platform.isWindows) {
      final currentExeDir = File(Platform.resolvedExecutable).parent.path;
      if (file.path.toLowerCase().endsWith('.exe')) {
        await Process.start(
          file.path,
          ['--auto-upgrade', '--dir=$currentExeDir'],
          mode: ProcessStartMode.detached,
        );
        return true;
      } else {
        await Process.start(
          'explorer.exe',
          ['/select,${file.path}'],
          mode: ProcessStartMode.detached,
        );
        return true;
      }
    }
    return false;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static Future<String> _defaultFetchManifest(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 6));
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode}', uri: uri);
      }
      return await utf8.decoder.bind(res).join().timeout(
        const Duration(seconds: 8),
      );
    } finally {
      client.close();
    }
  }

  static Future<File> _defaultDownloadFile(
    Uri uri,
    File destination,
    void Function(int received, int total) onProgress,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    final tempFile = File('${destination.path}.part');
    IOSink? sink;
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 10));
      final res = await req.close().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) {
        throw HttpException('HTTP ${res.statusCode}', uri: uri);
      }
      final total = res.contentLength;
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
      sink = tempFile.openWrite();
      var received = 0;
      await for (final chunk in res) {
        sink.add(chunk);
        received += chunk.length;
        onProgress(received, total);
      }
      await sink.flush();
      await sink.close();
      sink = null;

      if (total > 0 && received != total) {
        throw const HttpException('Incomplete download');
      }
      if (await destination.exists()) {
        await destination.delete();
      }
      return await tempFile.rename(destination.path);
    } catch (_) {
      await sink?.close();
      if (await tempFile.exists()) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
      rethrow;
    } finally {
      client.close();
    }
  }
}
