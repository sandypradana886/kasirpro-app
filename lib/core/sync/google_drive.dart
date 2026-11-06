import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Login Google + akses folder aplikasi tersembunyi di Google Drive
/// (appDataFolder): hanya aplikasi ini yang bisa membaca/menulisnya, tidak
/// terlihat di Drive pengguna, dan tidak bisa melihat file lain milik pengguna.
abstract final class GoogleAccount {
  static const scope = 'https://www.googleapis.com/auth/drive.appdata';

  /// Client ID OAuth jenis "Web application" dari Google Cloud Console.
  /// Diisi lewat --dart-define-from-file=admob.json (kunci GOOGLE_SERVER_CLIENT_ID).
  static const serverClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  static const _emailKey = 'cloud_account_email';

  static final email = ValueNotifier<String?>(null);
  static Future<void>? _init;

  static bool get configured => serverClientId.isNotEmpty;

  static Future<void> _ensureInit() => _init ??= () async {
        await GoogleSignIn.instance.initialize(serverClientId: configured ? serverClientId : null);
        final prefs = await SharedPreferences.getInstance();
        email.value = prefs.getString(_emailKey);
      }();

  /// Membaca akun tersimpan tanpa membuka dialog apa pun.
  static Future<void> load() async {
    try {
      await _ensureInit();
    } catch (e) {
      debugPrint('GoogleAccount.load: $e');
    }
  }

  static bool get signedIn => email.value != null;

  /// Login + minta izin Drive (dialog Google). Mengembalikan email.
  static Future<String> signIn() async {
    await _ensureInit();
    final account = await GoogleSignIn.instance.authenticate(scopeHint: const [scope]);
    await account.authorizationClient.authorizeScopes(const [scope]);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_emailKey, account.email);
    email.value = account.email;
    return account.email;
  }

  static Future<void> signOut() async {
    await _ensureInit();
    try {
      await GoogleSignIn.instance.disconnect();
    } catch (_) {
      await GoogleSignIn.instance.signOut();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_emailKey);
    email.value = null;
  }

  /// Header Authorization. [interactive] = boleh menampilkan dialog izin
  /// (hanya dari tombol); latar belakang memakai false.
  static Future<Map<String, String>?> headers({bool interactive = false}) async {
    await _ensureInit();
    if (!signedIn) return null;
    final client = GoogleSignIn.instance.authorizationClient;
    return client.authorizationHeaders(const [scope], promptIfNecessary: interactive);
  }
}

class DriveFile {
  const DriveFile(this.id, this.name);
  final String id;
  final String name;
}

class DriveException implements Exception {
  DriveException(this.status, this.body);
  final int status;
  final String body;
  bool get unauthorized => status == 401 || status == 403;
  @override
  String toString() => 'Google Drive $status: $body';
}

/// Klien REST Google Drive v3 untuk appDataFolder.
class DriveClient {
  DriveClient(this.headers, {http.Client? client}) : _http = client ?? http.Client();

  final Map<String, String> headers;
  final http.Client _http;

  static const _api = 'https://www.googleapis.com/drive/v3/files';
  static const _upload = 'https://www.googleapis.com/upload/drive/v3/files';
  static const _timeout = Duration(seconds: 60);

  void close() => _http.close();

  Future<List<DriveFile>> list(String namePrefix) async {
    final out = <DriveFile>[];
    String? page;
    do {
      final uri = Uri.parse(_api).replace(queryParameters: {
        'spaces': 'appDataFolder',
        'q': "name contains '${namePrefix.replaceAll("'", '')}' and trashed = false",
        'fields': 'nextPageToken, files(id, name)',
        'pageSize': '1000',
        if (page != null) 'pageToken': page,
      });
      final r = await _http.get(uri, headers: headers).timeout(_timeout);
      _check(r);
      final j = jsonDecode(r.body) as Map<String, Object?>;
      for (final f in (j['files'] as List? ?? const [])) {
        final m = f as Map;
        final name = m['name'] as String;
        if (name.startsWith(namePrefix)) out.add(DriveFile(m['id'] as String, name));
      }
      page = j['nextPageToken'] as String?;
    } while (page != null);
    return out;
  }

  Future<List<int>> download(String id) async {
    final r = await _http.get(Uri.parse('$_api/$id?alt=media'), headers: headers).timeout(_timeout);
    _check(r);
    return r.bodyBytes;
  }

  Future<void> upload(String name, List<int> bytes) async {
    const boundary = 'kasirpro_sync_boundary';
    final meta = jsonEncode({
      'name': name,
      'parents': ['appDataFolder'],
    });
    final body = <int>[
      ...utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
          '--$boundary\r\nContent-Type: application/gzip\r\n\r\n'),
      ...bytes,
      ...utf8.encode('\r\n--$boundary--'),
    ];
    final r = await _http
        .post(
          Uri.parse('$_upload?uploadType=multipart&fields=id'),
          headers: {...headers, 'Content-Type': 'multipart/related; boundary=$boundary'},
          body: body,
        )
        .timeout(_timeout);
    _check(r);
  }

  Future<void> delete(String id) async {
    final r = await _http.delete(Uri.parse('$_api/$id'), headers: headers).timeout(_timeout);
    if (r.statusCode == 404) return;
    _check(r);
  }

  void _check(http.Response r) {
    if (r.statusCode >= 200 && r.statusCode < 300) return;
    throw DriveException(r.statusCode, r.body.length > 300 ? r.body.substring(0, 300) : r.body);
  }
}
