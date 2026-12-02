// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexchat/api.dart';
import 'package:nexchat/client.dart';
import 'package:nexchat/main.dart';

class Offline implements Transport {
  @override
  Future<WireResponse> send(
    Uri uri,
    String method,
    Map<String, String> headers,
    String? body,
  ) => throw StateError('Unexpected network call');
  @override
  void close() {}
}

void main() {
  testWidgets('1k people use a lazy list and name/email search on a phone', (
    t,
  ) async {
    t.view.physicalSize = const Size(375, 812);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final c = NexClient(NexApi('https://test.example', transport: Offline()))
      ..me = {'id': 'me', 'name': 'Me', 'email': 'me@test.example'}
      ..busy = true;
    c.users = List.generate(
      1000,
      (i) => {
        'id': 'u$i',
        'name': 'Person ${i.toString().padLeft(4, '0')}',
        'email': 'person$i@example.test',
      },
    );
    await t.pumpWidget(MaterialApp(home: Workspace(client: c)));
    await t.tap(find.text('People'));
    await t.pump();
    expect(find.text('1000 of 1000 people'), findsOneWidget);
    expect(find.byType(ListTile).evaluate().length, lessThan(40));
    await t.enterText(find.byType(TextField), 'person999@');
    await t.pump();
    expect(find.text('1 of 1000 people'), findsOneWidget);
    expect(find.text('Person 0999'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.byTooltip('Clear search'));
    await t.pump();
    expect(find.text('1000 of 1000 people'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    c.dispose();
  });
}
