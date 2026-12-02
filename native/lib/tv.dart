// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'client.dart';

class TVHome extends StatefulWidget {
  final NexClient client;
  const TVHome({required this.client, super.key});
  @override
  State<TVHome> createState() => _TVHomeState();
}

class _TVHomeState extends State<TVHome> {
  final email = TextEditingController(),
      password = TextEditingController(),
      code = TextEditingController();
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.arrowUp): DirectionalFocusIntent(
          TraversalDirection.up,
        ),
        SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(
          TraversalDirection.down,
        ),
        SingleActivator(LogicalKeyboardKey.arrowLeft): DirectionalFocusIntent(
          TraversalDirection.left,
        ),
        SingleActivator(LogicalKeyboardKey.arrowRight): DirectionalFocusIntent(
          TraversalDirection.right,
        ),
      },
      child: FocusTraversalGroup(
        policy: ReadingOrderTraversalPolicy(),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('NexChat TV'),
            actions: [
              if (c.signedIn)
                TextButton(
                  onPressed: c.busy ? null : () => c.run(c.signOut),
                  child: const Text('Sign out'),
                ),
            ],
          ),
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (c.busy) const LinearProgressIndicator(),
                  if (c.error.isNotEmpty)
                    Text(c.error, style: const TextStyle(color: Colors.red)),
                  if (c.notice.isNotEmpty) Text(c.notice),
                  if (!c.signedIn)
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 520),
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              const Text(
                                'Use the same account as your active meeting device.',
                              ),
                              TextField(
                                controller: email,
                                autofocus: true,
                                decoration: const InputDecoration(
                                  labelText: 'Email',
                                ),
                              ),
                              TextField(
                                controller: password,
                                obscureText: true,
                                decoration: const InputDecoration(
                                  labelText: 'Password',
                                ),
                              ),
                              FilledButton(
                                onPressed: c.busy
                                    ? null
                                    : () => c.run(() async {
                                        await c.signIn(
                                          email.text,
                                          password.text,
                                        );
                                        password.clear();
                                      }),
                                child: const Text('Sign in'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (c.signedIn && !c.inCall)
                    Expanded(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 600),
                          child: ListView(
                            shrinkWrap: true,
                            children: [
                              const Text(
                                'On the active call choose Call devices → Add a companion, then enter its code here.',
                              ),
                              TextField(
                                controller: code,
                                autofocus: true,
                                maxLength: 24,
                                decoration: const InputDecoration(
                                  labelText: 'Device code',
                                ),
                              ),
                              FilledButton(
                                onPressed: c.busy
                                    ? null
                                    : () => c.run(() async {
                                        await c.joinCompanion(code.text);
                                        code.clear();
                                      }),
                                child: const Text('Connect TV'),
                              ),
                              const Text(
                                'Receive-only mode. Camera, microphone and screen publishing are disabled. Audio starts off.',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (c.inCall) ...[
                    Text(
                      c.title,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    Wrap(
                      spacing: 20,
                      children: [
                        FilledButton(
                          onPressed: () => c.run(
                            () => c.setCompanionAudio(!c.companionAudio),
                          ),
                          child: Text(
                            c.companionAudio
                                ? 'Mute TV audio'
                                : 'Enable TV audio',
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => c.run(c.leave),
                          child: const Text('Disconnect TV'),
                        ),
                      ],
                    ),
                    Expanded(child: _TVVideos(room: c.call!)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TVVideos extends StatelessWidget {
  final Room room;
  const _TVVideos({required this.room});
  @override
  Widget build(BuildContext context) {
    final tracks = <VideoTrack>[];
    for (final p in room.remoteParticipants.values) {
      for (final pub in p.videoTrackPublications) {
        final t = pub.track;
        if (t != null) tracks.add(t);
      }
    }
    if (tracks.isEmpty)
      return const Center(
        child: Text('Connected. Waiting for video or a shared screen.'),
      );
    return GridView.count(
      crossAxisCount: tracks.length == 1 ? 1 : 2,
      childAspectRatio: 16 / 9,
      children: tracks
          .map(
            (t) => Padding(
              padding: const EdgeInsets.all(8),
              child: VideoTrackRenderer(t, fit: VideoViewFit.contain),
            ),
          )
          .toList(),
    );
  }
}
