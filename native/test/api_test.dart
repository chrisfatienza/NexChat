import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexchat/api.dart';

class FakeTransport implements Transport {
  final List<(Uri, String, Map<String, String>, String?)> requests = [];
  final List<WireResponse> responses = [];
  Completer<WireResponse>? pending;
  @override
  Future<WireResponse> send(
    Uri u,
    String m,
    Map<String, String> h,
    String? b,
  ) async {
    requests.add((u, m, Map.of(h), b));
    return pending == null ? responses.removeAt(0) : pending!.future;
  }

  @override
  void close() {}
}

void main() {
  test('rejects insecure origins and credential-bearing URLs', () {
    for (final u in [
      'http://nexchat.test',
      'https://user:pass@nexchat.test',
      'https://nexchat.test/login',
      'https://nexchat.test?password=x',
      'https://nexchat.test:8096',
    ]) {
      expect(() => NexApi(u), throwsA(isA<ApiError>()));
    }
  });
  test('accepts canonical HTTPS origin', () {
    expect(
      NexApi.validateOrigin('https://www.nexchat.nexsights.co/').toString(),
      'https://www.nexchat.nexsights.co',
    );
  });
  test('media token destinations require approved WSS host', () {
    for (final u in [
      'ws://meet-media.nexsights.co',
      'wss://attacker.test',
      'wss://meet-media.nexsights.co:7880',
      'wss://x:y@meet-media.nexsights.co',
    ]) {
      expect(
        () => NexApi.validateMedia(u, 'meet-media.nexsights.co'),
        throwsA(isA<ApiError>()),
      );
    }
    expect(
      NexApi.validateMedia(
        'wss://meet-media.nexsights.co',
        'meet-media.nexsights.co',
      ).scheme,
      'wss',
    );
  });
  test(
    'login posts credentials, retains secure session only in memory',
    () async {
      final t = FakeTransport()
        ..responses.addAll([
          const WireResponse(200, '{}', [
            'nexchat=secret; Path=/; Secure; HttpOnly',
          ]),
          const WireResponse(200, '{"id":"me","csrf":"csrf-token"}'),
        ]);
      final a = NexApi('https://nexchat.test', transport: t);
      await a.signIn('me@example.test', 'fixture-password');
      expect(t.requests.first.$1.hasQuery, false);
      expect(t.requests.first.$2, 'POST');
      expect(jsonDecode(t.requests.first.$4!)['password'], 'fixture-password');
      expect(t.requests.last.$3['Cookie'], 'nexchat=secret');
      expect(a.csrf, 'csrf-token');
      a.clear();
      t.responses.add(const WireResponse(200, '[]'));
      await a.list('/api/rooms');
      expect(t.requests.last.$3.containsKey('Cookie'), false);
    },
  );
  test('guest cookie never goes to account endpoints', () async {
    final t = FakeTransport()
      ..responses.add(
        const WireResponse(200, '{}', [
          'nexchat_guest=guest; Path=/api/guest; Secure; HttpOnly',
        ]),
      );
    final a = NexApi('https://nexchat.test', transport: t);
    await a.call('/api/guest/request', method: 'POST', body: {});
    t.responses.addAll([
      const WireResponse(200, '{"csrf":"g"}'),
      const WireResponse(200, '[]'),
    ]);
    await a.guestSession();
    await a.list('/api/users');
    expect(t.requests[1].$3['Cookie'], 'nexchat_guest=guest');
    expect(t.requests[2].$3.containsKey('Cookie'), false);
  });
  test('CSRF header uses guest/account scope', () async {
    final t = FakeTransport()
      ..responses.addAll([
        const WireResponse(200, '{}'),
        const WireResponse(200, '{}'),
      ]);
    final a = NexApi('https://nexchat.test', transport: t)
      ..csrf = 'member-token'
      ..guestCsrf = 'guest-token';
    await a.call('/api/guest/token', method: 'POST');
    await a.call('/api/meetings/id/token', method: 'POST');
    expect(t.requests[0].$3['X-CSRF-Token'], 'guest-token');
    expect(t.requests[1].$3['X-CSRF-Token'], 'member-token');
  });
  test('redirects fail without forwarding credentials', () async {
    final t = FakeTransport()..responses.add(const WireResponse(302, ''));
    final a = NexApi('https://nexchat.test', transport: t);
    await expectLater(
      a.call('/api/login', method: 'POST', body: {'password': 'fixture'}),
      throwsA(isA<ApiError>()),
    );
    expect(t.requests.length, 1);
  });
  test('late responses cannot restore a signed-out cookie', () async {
    final t = FakeTransport()..pending = Completer<WireResponse>();
    final a = NexApi('https://nexchat.test', transport: t);
    final result = a.call('/api/login', method: 'POST', body: {});
    a.clear();
    t.pending!.complete(
      const WireResponse(200, '{}', ['nexchat=late; Path=/; Secure; HttpOnly']),
    );
    await expectLater(result, throwsA(isA<ApiError>()));
    t.pending = null;
    t.responses.add(const WireResponse(200, '[]'));
    await a.list('/api/rooms');
    expect(t.requests.last.$3.containsKey('Cookie'), false);
  });
  test('insecure and foreign cookies are rejected', () async {
    final t = FakeTransport()
      ..responses.addAll([
        const WireResponse(200, '{}', [
          'nexchat=bad; Path=/',
          'nexchat_guest=bad; Path=/api/guest; Secure; Domain=other.test',
        ]),
        const WireResponse(200, '[]'),
      ]);
    final a = NexApi('https://nexchat.test', transport: t);
    await a.call('/api/version');
    await a.list('/api/rooms');
    expect(t.requests.last.$3.containsKey('Cookie'), false);
  });
  test('caller cannot send requests to unrelated paths', () async {
    final a = NexApi('https://nexchat.test', transport: FakeTransport());
    for (final p in [
      'https://attacker.test',
      '/api/../secret',
      '/api/guest#password',
    ]) {
      await expectLater(a.call(p), throwsA(isA<ApiError>()));
    }
  });
  test('API errors preserve server permission denial', () async {
    final t = FakeTransport()
      ..responses.add(
        const WireResponse(403, '{"detail":"Room membership required"}'),
      );
    final a = NexApi('https://nexchat.test', transport: t);
    await expectLater(
      a.list('/api/rooms/private/messages'),
      throwsA(isA<ApiError>().having((e) => e.status, 'status', 403)),
    );
  });
}
