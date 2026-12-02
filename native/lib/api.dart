import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ApiError implements Exception {
  final int status;
  final String message;
  const ApiError(this.status, this.message);
  @override
  String toString() => message;
}

class WireResponse {
  final int status;
  final String body;
  final List<String> cookies;
  const WireResponse(this.status, this.body, [this.cookies = const []]);
}

abstract class Transport {
  Future<WireResponse> send(
    Uri uri,
    String method,
    Map<String, String> headers,
    String? body,
  );
  void close();
}

class IoTransport implements Transport {
  final HttpClient _client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 15);
  @override
  Future<WireResponse> send(
    Uri uri,
    String method,
    Map<String, String> headers,
    String? body,
  ) async {
    final request = await _client
        .openUrl(method, uri)
        .timeout(const Duration(seconds: 20));
    request.followRedirects =
        false; // Never forward a password/cookie through a redirect.
    headers.forEach(request.headers.set);
    if (body != null) request.write(body);
    final response = await request.close().timeout(const Duration(seconds: 20));
    final bytes = <int>[];
    await for (final chunk in response.timeout(const Duration(seconds: 20))) {
      if (bytes.length + chunk.length > 5 * 1024 * 1024) {
        throw const ApiError(
          413,
          'Server response exceeds the native client limit.',
        );
      }
      bytes.addAll(chunk);
    }
    return WireResponse(
      response.statusCode,
      utf8.decode(bytes),
      response.headers[HttpHeaders.setCookieHeader] ?? [],
    );
  }

  @override
  void close() => _client.close(force: true);
}

class NexApi {
  final Uri origin;
  final Transport transport;
  final Map<String, Cookie> _cookies = {};
  String csrf = '', guestCsrf = '', deviceId = '';
  int _epoch = 0;
  NexApi(String server, {Transport? transport})
    : origin = validateOrigin(server),
      transport = transport ?? IoTransport();

  static Uri validateOrigin(String server) {
    final u = Uri.tryParse(server.trim());
    if (u == null ||
        u.scheme != 'https' ||
        u.host.isEmpty ||
        u.userInfo.isNotEmpty ||
        (u.hasPort && u.port != 443) ||
        (u.path.isNotEmpty && u.path != '/') ||
        u.hasQuery ||
        u.hasFragment) {
      throw const ApiError(
        400,
        'Use an HTTPS server origin without credentials, path or query.',
      );
    }
    return Uri(scheme: 'https', host: u.host);
  }

  static Uri validateMedia(String server, String approvedHost) {
    final u = Uri.tryParse(server);
    if (u == null ||
        u.scheme != 'wss' ||
        u.host != approvedHost ||
        u.userInfo.isNotEmpty ||
        (u.hasPort && u.port != 443) ||
        u.hasQuery ||
        u.hasFragment) {
      throw const ApiError(
        400,
        'The media server does not match the approved secure media host.',
      );
    }
    return u;
  }

  void clear() {
    _epoch++;
    csrf = guestCsrf = '';
    _cookies.clear();
  }

  void close() {
    clear();
    transport.close();
  }

  Future<dynamic> call(
    String path, {
    String method = 'GET',
    Object? body,
  }) async {
    if (!path.startsWith('/api/') ||
        path.contains('://') ||
        path.contains('#') ||
        path.contains('..')) {
      throw const ApiError(400, 'Invalid API path.');
    }
    final epoch = _epoch, uri = origin.resolve(path);
    if (uri.host != origin.host || uri.scheme != 'https')
      throw const ApiError(400, 'Invalid destination.');
    final guest = uri.path.startsWith('/api/guest/');
    final headers = <String, String>{
      'Accept': 'application/json',
      'Origin': origin.toString(),
      'User-Agent': 'NexChat-Native/0.4.11',
      if (deviceId.isNotEmpty) 'X-NexChat-Device': deviceId,
      if (method != 'GET') 'X-CSRF-Token': guest ? guestCsrf : csrf,
      if (body != null) 'Content-Type': 'application/json; charset=utf-8',
    };
    final cookies = _cookies.values.where(
      (c) =>
          c.secure &&
          (c.expires == null || c.expires!.isAfter(DateTime.now().toUtc())) &&
          (uri.path == (c.path ?? '/') ||
              uri.path.startsWith(
                (c.path ?? '/').endsWith('/') ? (c.path ?? '/') : '${c.path}/',
              )),
    );
    if (cookies.isNotEmpty)
      headers['Cookie'] = cookies.map((c) => '${c.name}=${c.value}').join('; ');
    final result = await transport.send(
      uri,
      method,
      headers,
      body == null ? null : jsonEncode(body),
    );
    if (epoch != _epoch)
      throw const ApiError(409, 'Session changed. Sign in again.');
    for (final line in result.cookies) {
      final Cookie c;
      try {
        c = Cookie.fromSetCookieValue(line);
      } catch (_) {
        continue;
      }
      if (!['nexchat', 'nexchat_guest'].contains(c.name)) continue;
      if (c.value.isEmpty || c.maxAge == 0) {
        _cookies.remove(c.name);
        continue;
      }
      if (!c.secure ||
          (c.domain != null &&
              c.domain!.replaceFirst(RegExp(r'^\.'), '') != origin.host))
        continue;
      if (c.name == 'nexchat_guest' && c.path != '/api/guest') continue;
      if (c.name == 'nexchat' && c.path != '/') continue;
      _cookies[c.name] = c;
    }
    dynamic value;
    try {
      value = jsonDecode(result.body);
    } catch (_) {
      value = null;
    }
    if (result.status < 200 || result.status >= 300) {
      if (result.status >= 300 && result.status < 400)
        throw const ApiError(
          502,
          'Server redirected the API. Check the canonical HTTPS hostname.',
        );
      final detail = value is Map && value['detail'] is String
          ? value['detail'] as String
          : 'Request failed (${result.status}).';
      throw ApiError(result.status, detail);
    }
    return value;
  }

  Future<Map<String, dynamic>> map(
    String path, {
    String method = 'GET',
    Object? body,
  }) async {
    final v = await call(path, method: method, body: body);
    if (v is! Map<String, dynamic>)
      throw const ApiError(502, 'Unexpected server response.');
    return v;
  }

  Future<List<Map<String, dynamic>>> list(String path) async {
    final v = await call(path);
    if (v is! List) throw const ApiError(502, 'Unexpected server response.');
    return v.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<Map<String, dynamic>> signIn(String email, String password) async {
    clear();
    await call(
      '/api/login',
      method: 'POST',
      body: {'email': email.trim(), 'password': password},
    );
    final me = await map('/api/me');
    csrf = me['csrf'] as String;
    return me;
  }

  Future<Map<String, dynamic>> guestSession() async {
    final s = await map('/api/guest/session');
    guestCsrf = s['csrf'] as String? ?? '';
    return s;
  }
}
