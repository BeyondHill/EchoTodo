import 'dart:convert';
import 'dart:io';
import '../domain/cloud_sync.dart';
import '../domain/models.dart';

class CloudConfig {
  final String baseUrl;
  final CloudSession? session;
  const CloudConfig({this.baseUrl = defaultApiBaseUrl, this.session});

  CloudConfig copyWith({String? baseUrl, Object? session = _keepSession}) =>
      CloudConfig(
        baseUrl: baseUrl ?? this.baseUrl,
        session: identical(session, _keepSession)
            ? this.session
            : session as CloudSession?,
      );
}

const _keepSession = Object();

abstract class CloudSessionStorage {
  String get baseUrl;
  CloudSession? readSession();
  Future<void> load();
  Future<void> writeSession(CloudSession? session);
  Future<void> writeBaseUrl(String baseUrl);
}

class FileCloudSessionStorage implements CloudSessionStorage {
  final Directory directory;
  CloudConfig _config = const CloudConfig();
  FileCloudSessionStorage(this.directory);

  File get _file => File('${directory.path}${Platform.pathSeparator}cloud_session.json');

  @override
  String get baseUrl => _config.baseUrl;

  @override
  CloudSession? readSession() => _config.session;

  @override
  Future<void> load() async {
    if (!await _file.exists()) {
      _config = const CloudConfig();
      return;
    }
    try {
      final decoded = jsonDecode(await _file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        _config = const CloudConfig();
        return;
      }
      final rawUrl = decoded['baseUrl'];
      final url = rawUrl is String && rawUrl.trim().isNotEmpty
          ? normalizeApiBaseUrl(rawUrl)
          : defaultApiBaseUrl;
      final rawSession = decoded['session'];
      final session = rawSession == null
          ? null
          : CloudSession.fromJson(rawSession);
      _config = CloudConfig(baseUrl: url, session: session);
    } catch (_) {
      // Corrupt session cache never touches local tasks; fall back to signed-out guest mode.
      _config = const CloudConfig();
    }
  }

  Future<void> _persist(CloudConfig next) async {
    await directory.create(recursive: true);
    final pending = File(
      '${directory.path}${Platform.pathSeparator}cloud_session.pending.json',
    );
    await pending.writeAsString(
      jsonEncode({
        'baseUrl': next.baseUrl,
        'session': next.session?.toJson(),
      }),
      flush: true,
    );
    if (await _file.exists()) await _file.delete();
    await pending.rename(_file.path);
    _config = next;
  }

  @override
  Future<void> writeSession(CloudSession? session) =>
      _persist(_config.copyWith(session: session));

  @override
  Future<void> writeBaseUrl(String baseUrl) async {
    final normalized = normalizeApiBaseUrl(baseUrl);
    if (normalized == _config.baseUrl) return;
    // Switching server URL invalidates any cached session from the previous endpoint.
    await _persist(CloudConfig(baseUrl: normalized, session: null));
  }
}

class LocalReviewNotesStorage {
  final Directory directory;
  LocalReviewNotesStorage(this.directory);

  File get _file =>
      File('${directory.path}${Platform.pathSeparator}review_notes.json');

  String _scopeKey(String baseUrl, String? userId) =>
      userId == null ? 'guest' : '$baseUrl::$userId';

  Future<Map<String, dynamic>> _readAll() async {
    if (!await _file.exists()) return {};
    try {
      final decoded = jsonDecode(await _file.readAsString());
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }

  Future<Map<String, String>> load(String baseUrl, String? userId) async {
    final all = await _readAll();
    final bucket = all[_scopeKey(baseUrl, userId)];
    if (bucket is! Map<String, dynamic>) return const {};
    final out = <String, String>{};
    for (final entry in bucket.entries) {
      if (validDay(entry.key) && entry.value is String) {
        out[entry.key] = entry.value as String;
      }
    }
    return out;
  }

  Future<void> save(
    String baseUrl,
    String? userId,
    Map<String, String> notes,
  ) async {
    final all = await _readAll();
    all[_scopeKey(baseUrl, userId)] = notes;
    await directory.create(recursive: true);
    final pending = File(
      '${directory.path}${Platform.pathSeparator}review_notes.pending.json',
    );
    await pending.writeAsString(jsonEncode(all), flush: true);
    if (await _file.exists()) await _file.delete();
    await pending.rename(_file.path);
  }
}
