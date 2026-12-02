import 'dart:io';
// Compatibility import for Flutter 3.38 through 3.50.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'client.dart';

Widget deviceTransferIcon() => Row(
  mainAxisSize: MainAxisSize.min,
  children: Platform.isAndroid || Platform.isIOS
      ? const [
          Icon(Icons.phone_android),
          Icon(Icons.arrow_forward, size: 16),
          Icon(Icons.laptop),
        ]
      : const [
          Icon(Icons.laptop),
          Icon(Icons.arrow_forward, size: 16),
          Icon(Icons.phone_android),
        ],
);

Future<void> showCallDevices(BuildContext context, NexClient c) async {
  final code = TextEditingController();
  try {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AnimatedBuilder(
        animation: c,
        builder: (_, __) => AlertDialog(
          title: const Text('Call devices'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (c.error.isNotEmpty) Text(c.error),
                  if (!c.inCall) ...[
                    const Text(
                      'Sign in with the same account as your active call. Enter its one-use device code.',
                    ),
                    TextField(
                      controller: code,
                      decoration: const InputDecoration(
                        labelText: 'Device code',
                      ),
                      maxLength: 24,
                    ),
                    FilledButton(
                      onPressed: c.busy
                          ? null
                          : () => c.run(() => c.joinCompanion(code.text)),
                      child: const Text('Connect device'),
                    ),
                  ] else if (c.receiveOnly) ...[
                    const Text(
                      'Connected as a receive-only companion. Audio starts off.',
                    ),
                    SwitchListTile(
                      title: const Text('Companion audio'),
                      value: c.companionAudio,
                      onChanged: c.busy
                          ? null
                          : (v) => c.run(() => c.setCompanionAudio(v)),
                    ),
                    FilledButton.icon(
                      onPressed: c.busy ? null : () => c.run(c.transferHere),
                      icon: deviceTransferIcon(),
                      label: const Text('Transfer call here'),
                    ),
                    OutlinedButton(
                      onPressed: c.busy ? null : () => c.run(c.leave),
                      child: const Text('Disconnect companion'),
                    ),
                  ] else ...[
                    const Text(
                      'Add a second display or move this call to another signed-in device. Codes expire after three minutes. The current call stays active during preview.',
                    ),
                    FilledButton.icon(
                      onPressed: c.busy
                          ? null
                          : () => c.run(() async {
                              await c.createDeviceHandoff('transfer');
                            }),
                      icon: deviceTransferIcon(),
                      label: const Text('Transfer to another device'),
                    ),
                    OutlinedButton.icon(
                      onPressed: c.busy
                          ? null
                          : () => c.run(() async {
                              await c.createDeviceHandoff('add');
                            }),
                      icon: const Icon(Icons.devices),
                      label: const Text('Add a companion'),
                    ),
                    if (c.sourceHandoff != null) ...[
                      SelectableText(
                        c.sourceHandoff!['code'].toString(),
                        style: Theme.of(ctx).textTheme.headlineSmall,
                      ),
                      SelectableText(c.sourceHandoff!['link'].toString()),
                      TextButton(
                        onPressed: c.busy
                            ? null
                            : () => c.run(() async {
                                await c.api.call(
                                  '/api/device-handoffs/${c.sourceHandoff!['id']}/cancel',
                                  method: 'POST',
                                );
                                c.sourceHandoff = null;
                                c.changed();
                              }),
                        child: const Text('Cancel device connection'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  } finally {
    code.dispose();
  }
}

Future<void> showCallMore(
  BuildContext context,
  NexClient c,
) => showDialog<void>(
  context: context,
  builder: (ctx) => AnimatedBuilder(
    animation: c,
    builder: (_, __) => AlertDialog(
      title: const Text('More call options'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (c.capabilities['mic_control'] == 1 && !c.receiveOnly)
                CheckboxListTile(
                  title: const Text('Allow presenter to control my microphone'),
                  subtitle: const Text(
                    'Off by default. You control your microphone.',
                  ),
                  value: c.micPermission,
                  onChanged: c.busy || !c.connected
                      ? null
                      : (v) => c.run(() => c.allowMicControl(v ?? false)),
                ),
              if (!c.receiveOnly)
                SwitchListTile(
                  title: const Text('Share device audio'),
                  subtitle: const Text(
                    'Availability depends on the platform and selected source.',
                  ),
                  value: c.shareAudio,
                  onChanged:
                      c.busy ||
                          (c.call?.localParticipant?.isScreenShareEnabled() ??
                              false)
                      ? null
                      : (v) {
                          c.shareAudio = v;
                          c.changed();
                        },
                ),
              if (c.signedIn)
                ListTile(
                  leading: const Icon(Icons.devices),
                  title: const Text('Call devices'),
                  onTap: () {
                    Navigator.pop(ctx);
                    showCallDevices(context, c);
                  },
                ),
              if (c.signedIn &&
                  !c.receiveOnly &&
                  c.collaboration['can_manage'] == true)
                ListTile(
                  leading: const Icon(Icons.call_end, color: Colors.red),
                  title: const Text('End call for everyone'),
                  onTap: () async {
                    final yes = await showDialog<bool>(
                      context: ctx,
                      builder: (confirm) => AlertDialog(
                        title: const Text('End call for everyone?'),
                        content: const Text(
                          'This ends the session, breakout rooms and companion connections. Participants cannot resume this finished call.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(confirm, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(confirm, true),
                            child: const Text('End for everyone'),
                          ),
                        ],
                      ),
                    );
                    if (yes == true) await c.run(c.endForEveryone);
                  },
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
      ],
    ),
  ),
);
