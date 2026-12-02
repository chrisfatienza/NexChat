// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexchat/main.dart';

void main() {
  for (final size in [
    const Size(360, 740),
    const Size(768, 1024),
    const Size(1440, 900),
  ]) {
    testWidgets('login and guest entry fit ${size.width} x ${size.height}', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const NexChatApp());
      await tester.pump();
      expect(find.text('NexChat'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Join as guest'));
      await tester.pump();
      expect(find.text('Meeting ID'), findsOneWidget);
      expect(find.text('Request to join'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
    });
  }
}
