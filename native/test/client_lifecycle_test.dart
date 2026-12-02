import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexchat/api.dart';
import 'package:nexchat/client.dart';

class PendingToken implements Transport {
  final answer = Completer<WireResponse>();
  @override
  Future<WireResponse> send(
    Uri uri,
    String method,
    Map<String, String> headers,
    String? body,
  ) => answer.future;
  @override
  void close() {}
}

void main() {
  test(
    'leaving during a pending token request cannot reconnect the cancelled meeting',
    () async {
      final transport = PendingToken();
      final client =
          NexClient(NexApi('https://test.example', transport: transport))
            ..me = {'id': 'me'}
            ..meeting = {
              'id': 'meeting-one',
              'room_id': 'private-one',
              'title': 'Private meeting',
            }
            ..busy = true;
      final pending = client.connect();
      await client.leave();
      transport.answer.complete(
        const WireResponse(
          200,
          '{"url":"wss://meet-media.nexsights.co","token":"fixture-not-used"}',
        ),
      );
      await pending;
      expect(client.call, isNull);
      expect(client.meeting, isNull);
      expect(client.me?['id'], 'me');
      client.dispose();
    },
  );
}
