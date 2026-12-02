// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexchat/api.dart';
import 'package:nexchat/client.dart';
import 'package:nexchat/tv.dart';

void main() {
  test('Device identifiers are valid distinct UUIDv4 values', () {
    final a = NexClient.newDeviceId(), b = NexClient.newDeviceId();
    expect(
      RegExp(
        r'^[a-f0-9]{8}-[a-f0-9]{4}-4[a-f0-9]{3}-[89ab][a-f0-9]{3}-[a-f0-9]{12}$',
      ).hasMatch(a),
      true,
    );
    expect(a, isNot(b));
  });
  for (final size in [const Size(1280, 720), const Size(1920, 1080)]) {
    testWidgets('TV sign-in and D-pad fit $size', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final c = NexClient(NexApi(defaultServer));
      await t.pumpWidget(MaterialApp(home: TVHome(client: c)));
      await t.pump();
      expect(find.text('NexChat TV'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.pump();
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      c.dispose();
    });
  }
}
