import 'dart:async';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexchat/api.dart';
import 'package:nexchat/client.dart';
import 'package:nexchat/main.dart';

class NoNetwork implements Transport {
  @override
  Future<WireResponse> send(
    Uri u,
    String m,
    Map<String, String> h,
    String? b,
  ) => throw StateError('Unexpected test network request');
  @override
  void close() {}
}

NexClient
fixture() => NexClient(NexApi('https://test.example', transport: NoNetwork()))
  ..me = {'id': 'me', 'name': 'Me', 'email': 'me@example.test'}
  ..busy = true
  ..rooms = [
    {
      'id': 'private-a',
      'name': 'Private A',
      'kind': 'channel',
      'owner': 'me',
      'members': ['me'],
    },
    {
      'id': 'private-b',
      'name': 'Private B',
      'kind': 'channel',
      'owner': 'me',
      'members': ['me'],
    },
  ]
  ..selectedRoom = {
    'id': 'private-a',
    'name': 'Private A',
    'kind': 'channel',
    'members': ['me'],
  }
  ..messages = [
    {
      'id': 'm',
      'user_id': 'other',
      'name':
          'An exceptionally long participant display name that must wrap or truncate on a phone',
      'body': 'PRIVATE-VIEW-SENTINEL',
      'revision': 0,
      'deleted': false,
      'attachments': [],
    },
  ];
void main() {
  testWidgets(
    'private chat fits phone and draft clears when conversation changes',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = fixture();
      await tester.pumpWidget(NexChatApp(client: c));
      await tester.pump();
      expect(find.text('PRIVATE-VIEW-SENTINEL'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), 'PRIVATE-DRAFT');
      c.selectedRoom = {
        'id': 'private-b',
        'name': 'Private B',
        'kind': 'channel',
        'members': ['me'],
      };
      c.messages = [];
      c.changed();
      await tester.pump();
      expect(find.text('PRIVATE-DRAFT'), findsNothing);
      expect(find.text('PRIVATE-VIEW-SENTINEL'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      await tester.pump();
    },
  );
  testWidgets(
    'account reset discards open private dialogs and old conversation',
    (tester) async {
      final c = fixture();
      await tester.pumpWidget(NexChatApp(client: c));
      await tester.pump();
      final context = tester.element(find.byType(Scaffold).first);
      unawaited(
        showDialog<void>(
          context: context,
          builder: (_) =>
              const AlertDialog(content: Text('PRIVATE-DIALOG-SENTINEL')),
        ),
      );
      await tester.pump();
      expect(find.text('PRIVATE-DIALOG-SENTINEL'), findsOneWidget);
      await c.reset();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('PRIVATE-DIALOG-SENTINEL'), findsNothing);
      expect(find.text('PRIVATE-VIEW-SENTINEL'), findsNothing);
      expect(find.text('Email'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      await tester.pump();
    },
  );
}
