import 'dart:async';
import 'dart:io';
// Compatibility import for Flutter 3.38; deprecated re-export in Flutter 3.50.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:url_launcher/url_launcher.dart';
import 'api.dart';
import 'client.dart';
import 'device_ui.dart';
import 'tv.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NexChatApp());
}

class NexChatApp extends StatefulWidget {
  final NexClient? client;
  const NexChatApp({this.client, super.key});
  @override
  State<NexChatApp> createState() => _NexChatAppState();
}

class _NexChatAppState extends State<NexChatApp> with WidgetsBindingObserver {
  late final NexClient client =
      widget.client ?? NexClient(NexApi(defaultServer));
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    client.appActive = state == AppLifecycleState.resumed;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.client == null) client.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: client,
    builder: (_, __) => MaterialApp(
      key: ValueKey('${client.me?['id']}:${client.guest?['guest']?['id']}'),
      title: 'NexChat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff087f83)),
        useMaterial3: true,
      ),
      home: const bool.fromEnvironment('NEXCHAT_TV')
          ? TVHome(client: client)
          : client.inCall
          ? MeetingPage(client: client)
          : client.signedIn
          ? Workspace(client: client)
          : client.isGuest
          ? GuestLobby(client: client)
          : LoginPage(client: client),
    ),
  );
}

class StatusStrip extends StatelessWidget {
  final NexClient client;
  const StatusStrip(this.client, {super.key});
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (client.busy) const LinearProgressIndicator(minHeight: 2),
      if (client.error.isNotEmpty || client.notice.isNotEmpty)
        Material(
          color: client.error.isNotEmpty
              ? Theme.of(context).colorScheme.errorContainer
              : Theme.of(context).colorScheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Icon(
                  client.error.isNotEmpty
                      ? Icons.error_outline
                      : Icons.info_outline,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    client.error.isNotEmpty ? client.error : client.notice,
                    maxLines: 4,
                  ),
                ),
                IconButton(
                  tooltip: 'Dismiss message',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    client.error = client.notice = '';
                    client.changed();
                  },
                ),
              ],
            ),
          ),
        ),
    ],
  );
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    ) ??
    false;
String labelTime(dynamic value) {
  final d = DateTime.tryParse(value.toString())?.toLocal();
  return d == null
      ? ''
      : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

String initials(String s) => s
    .trim()
    .split(RegExp(r'\s+'))
    .where((e) => e.isNotEmpty)
    .take(2)
    .map((e) => String.fromCharCode(e.runes.first))
    .join()
    .toUpperCase();
Future<void> webWorkspace(NexClient client) async {
  if (!await launchUrl(client.api.origin, mode: LaunchMode.externalApplication))
    throw const ApiError(500, 'Could not open the web workspace.');
}

class LoginPage extends StatefulWidget {
  final NexClient client;
  const LoginPage({required this.client, super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final email = TextEditingController(),
      password = TextEditingController(),
      code = TextEditingController(),
      name = TextEditingController(),
      passcode = TextEditingController();
  bool guest = false;
  @override
  void dispose() {
    for (final c in [email, password, code, name, passcode]) {
      c.clear();
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('NexChat'),
      actions: [
        TextButton(
          onPressed: () => showAboutDialog(
            context: context,
            applicationName: 'NexChat',
            applicationVersion: '$nativeVersion native preview',
            children: [
              const Text(
                'Native meetings and private workspace client. Screen/audio capture depends on OS permissions and available capture sources.',
              ),
            ],
          ),
          child: const Text('About'),
        ),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          StatusStrip(widget.client),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Icon(Icons.forum_outlined, size: 58),
                      const SizedBox(height: 18),
                      Text(
                        'One workspace. Every conversation.',
                        style: Theme.of(context).textTheme.headlineMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        widget.client.api.origin.host,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 28),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(
                            value: false,
                            label: Text('Sign in'),
                            icon: Icon(Icons.person_outline),
                          ),
                          ButtonSegment(
                            value: true,
                            label: Text('Join as guest'),
                            icon: Icon(Icons.video_call_outlined),
                          ),
                        ],
                        selected: {guest},
                        onSelectionChanged: widget.client.busy
                            ? null
                            : (v) => setState(() => guest = v.first),
                      ),
                      const SizedBox(height: 24),
                      if (!guest) ...[
                        TextField(
                          controller: email,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: password,
                          obscureText: true,
                          enableSuggestions: false,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            border: OutlineInputBorder(),
                          ),
                          onSubmitted: (_) => signIn(),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: widget.client.busy ? null : signIn,
                          icon: const Icon(Icons.login),
                          label: const Text('Sign in'),
                        ),
                      ] else ...[
                        TextField(
                          controller: code,
                          decoration: const InputDecoration(
                            labelText: 'Meeting ID',
                            border: OutlineInputBorder(),
                          ),
                          keyboardType: TextInputType.number,
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: name,
                          maxLength: 80,
                          decoration: const InputDecoration(
                            labelText: 'Your name',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: passcode,
                          obscureText: true,
                          enableSuggestions: false,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Meeting passcode',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: widget.client.busy
                              ? null
                              : () => widget.client.run(() async {
                                  if (code.text.trim().isEmpty ||
                                      name.text.trim().isEmpty)
                                    throw const ApiError(
                                      400,
                                      'Enter a meeting ID and your name.',
                                    );
                                  final secret = passcode.text;
                                  passcode.clear();
                                  await widget.client.requestGuest(
                                    code.text,
                                    name.text,
                                    secret,
                                  );
                                }),
                          icon: const Icon(Icons.meeting_room_outlined),
                          label: const Text('Request to join'),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => widget.client.run(
                          () => webWorkspace(widget.client),
                        ),
                        child: const Text('Account recovery / web workspace'),
                      ),
                      const Text(
                        'Microphone and camera stay off when joining. Credentials are kept only for the current app session.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
  void signIn() => widget.client.run(() async {
    final secret = password.text;
    password.clear();
    await widget.client.signIn(email.text, secret);
  });
}

class GuestLobby extends StatelessWidget {
  final NexClient client;
  const GuestLobby({required this.client, super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(client.title)),
    body: SafeArea(
      child: Column(
        children: [
          StatusStrip(client),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        client.guestStatus == 'admitted'
                            ? Icons.check_circle_outline
                            : Icons.hourglass_empty,
                        size: 64,
                      ),
                      const SizedBox(height: 20),
                      Text(
                        client.guestStatus == 'admitted'
                            ? 'You are admitted'
                            : client.guestStatus == 'pending'
                            ? 'Waiting for the organizer'
                            : 'Guest session: ${client.guestStatus}',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Your microphone and camera are off. Guest access does not include private group conversations.',
                      ),
                      const SizedBox(height: 24),
                      if (client.guestStatus == 'admitted')
                        FilledButton.icon(
                          onPressed: client.busy
                              ? null
                              : () => client.run(client.connect),
                          icon: const Icon(Icons.video_call),
                          label: const Text('Join meeting'),
                        ),
                      TextButton(
                        onPressed: client.busy
                            ? null
                            : () => client.run(client.leave),
                        child: const Text('Leave guest session'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class Workspace extends StatefulWidget {
  final NexClient client;
  const Workspace({required this.client, super.key});
  @override
  State<Workspace> createState() => _WorkspaceState();
}

class _WorkspaceState extends State<Workspace> {
  int tab = 0;
  final peopleSearch = TextEditingController();
  @override
  void dispose() {
    peopleSearch.dispose();
    super.dispose();
  }

  NexClient get client => widget.client;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 850;
      final content = switch (tab) {
        0 => ChatPane(
          key: ValueKey('${client.me?['id']}:${client.selectedRoom?['id']}'),
          client: client,
        ),
        1 => meetingList(),
        _ => people(),
      };
      return Scaffold(
        appBar: AppBar(
          title: const Text('NexChat'),
          actions: [
            IconButton(
              tooltip: 'Call devices',
              onPressed: () => showCallDevices(context, client),
              icon: const Icon(Icons.devices),
            ),
            if (client.meeting != null)
              TextButton.icon(
                onPressed: () => client.run(client.connect),
                icon: const Icon(Icons.video_call),
                label: const Text('Join meeting'),
              ),
            IconButton(
              tooltip: 'Web workspace',
              onPressed: () => client.run(() => webWorkspace(client)),
              icon: const Icon(Icons.open_in_browser),
            ),
            IconButton(
              tooltip: 'Sign out',
              onPressed: () async {
                if (await confirm(
                  context,
                  'Sign out?',
                  'This clears this account’s private content from the app.',
                ))
                  await client.run(client.signOut);
              },
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              StatusStrip(client),
              Expanded(
                child: Row(
                  children: [
                    if (wide)
                      NavigationRail(
                        selectedIndex: tab,
                        onDestinationSelected: (v) => setState(() => tab = v),
                        labelType: NavigationRailLabelType.all,
                        destinations: const [
                          NavigationRailDestination(
                            icon: Icon(Icons.chat_bubble_outline),
                            label: Text('Chats'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.calendar_month),
                            label: Text('Meetings'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.people_outline),
                            label: Text('People'),
                          ),
                        ],
                      ),
                    if (tab == 0 && wide)
                      SizedBox(width: 260, child: roomList()),
                    Expanded(child: content),
                  ],
                ),
              ),
            ],
          ),
        ),
        drawer: !wide && tab == 0
            ? Drawer(child: SafeArea(child: roomList(closeDrawer: true)))
            : null,
        bottomNavigationBar: wide
            ? null
            : NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: (v) => setState(() => tab = v),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.chat_bubble_outline),
                    label: 'Chats',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.calendar_month),
                    label: 'Meetings',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.people_outline),
                    label: 'People',
                  ),
                ],
              ),
        floatingActionButton: tab == 0
            ? FloatingActionButton(
                tooltip: 'Create private group',
                onPressed: () => conversation(),
                child: const Icon(Icons.group_add_outlined),
              )
            : tab == 1
            ? FloatingActionButton(
                tooltip: 'Schedule meeting',
                onPressed: () => schedule(),
                child: const Icon(Icons.add),
              )
            : null,
      );
    },
  );
  Widget roomList({bool closeDrawer = false}) => Column(
    children: [
      const Padding(
        padding: EdgeInsets.all(18),
        child: Text(
          'Your conversations',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      Expanded(
        child: ListView(
          children: client.rooms
              .map(
                (r) => ListTile(
                  selected: client.selectedRoom?['id'] == r['id'],
                  leading: Icon(
                    r['id'] == 'general'
                        ? Icons.public
                        : r['kind'] == 'direct'
                        ? Icons.lock_outline
                        : Icons.group_outlined,
                  ),
                  title: Text(roomName(r)),
                  subtitle: Text(
                    r['id'] == 'general'
                        ? 'All workspace members'
                        : 'Members only',
                  ),
                  onTap: () {
                    if (closeDrawer) Navigator.pop(context);
                    client.run(() => client.selectRoom(r['id'] as String));
                  },
                ),
              )
              .toList(),
        ),
      ),
    ],
  );
  String roomName(Map r) {
    if (r['kind'] != 'direct') return r['name'].toString();
    final ids = r['members'] as List;
    for (final u in client.users) {
      if (u['id'] != client.me!['id'] && ids.contains(u['id']))
        return u['name'].toString();
    }
    return r['name'].toString();
  }

  Widget meetingList() => RefreshIndicator(
    onRefresh: () => client.run(client.refreshWorkspace),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        Text(
          'Meeting calendar',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 10),
        if (client.meetings.isEmpty)
          const Padding(
            padding: EdgeInsets.all(30),
            child: Text(
              'No meetings in your conversations. Select a conversation and schedule one.',
            ),
          ),
        ...client.meetings.map(
          (m) => Card(
            child: ListTile(
              title: Text(m['title'].toString()),
              subtitle: Text(
                '${labelTime(m['start'])}\n${m['room_name'] ?? ''}',
              ),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'join') await join(m);
                  if (v == 'invite') await invitation(m);
                  if (v == 'edit') await schedule(m);
                  if (v == 'delete' &&
                      mounted &&
                      await confirm(
                        context,
                        'Delete meeting?',
                        'Delete this meeting and its meeting records? End active calls and export needed records first.',
                      ))
                    await client.run(
                      () => client.deleteMeeting(m['id'] as String),
                    );
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'join', child: Text('Join')),
                  const PopupMenuItem(
                    value: 'invite',
                    child: Text('Meeting ID / invitation'),
                  ),
                  if (m['owner'] == client.me!['id']) ...[
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Modify schedule'),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete meeting'),
                    ),
                  ],
                ],
              ),
              onTap: () => join(m),
            ),
          ),
        ),
      ],
    ),
  );
  Widget people() {
    final query = peopleSearch.text.trim().toLowerCase();
    final matches =
        client.users
            .where(
              (u) =>
                  query.isEmpty ||
                  ('${u['name']} ${u['email']}').toLowerCase().contains(query),
            )
            .toList()
          ..sort(
            (a, b) => a['name'].toString().toLowerCase().compareTo(
              b['name'].toString().toLowerCase(),
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: TextField(
            controller: peopleSearch,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Search people by name or email',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        peopleSearch.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text('${matches.length} of ${client.users.length} people'),
        ),
        if (matches.isEmpty)
          const Expanded(
            child: Center(child: Text('No people match your search.')),
          )
        else
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              itemCount: matches.length,
              itemBuilder: (context, index) {
                final u = matches[index];
                return ListTile(
                  key: ValueKey('person-${u['id']}'),
                  leading: CircleAvatar(
                    child: Text(initials(u['name'].toString())),
                  ),
                  title: Text(
                    u['name'].toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    u['email'].toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: u['id'] == client.me!['id']
                      ? const Text('You')
                      : IconButton(
                          tooltip: 'Start private chat',
                          icon: const Icon(Icons.chat_outlined),
                          onPressed: () => client.run(() async {
                            await client.createConversation(
                              u['name'].toString(),
                              [u['id'] as String],
                              direct: true,
                            );
                            if (mounted) setState(() => tab = 0);
                          }),
                        ),
                );
              },
            ),
          ),
      ],
    );
  }

  Future<void> conversation() async {
    final name = TextEditingController();
    final members = <String>{};
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, update) => AlertDialog(
          title: const Text('New private group'),
          content: SizedBox(
            width: 420,
            height: 380,
            child: Column(
              children: [
                TextField(
                  controller: name,
                  maxLength: 80,
                  decoration: const InputDecoration(labelText: 'Group name'),
                ),
                const Text(
                  'Only selected members can access this group. Added members can read its existing history.',
                ),
                Expanded(
                  child: ListView(
                    children: client.users
                        .where((u) => u['id'] != client.me!['id'])
                        .map(
                          (u) => CheckboxListTile(
                            title: Text(u['name'].toString()),
                            value: members.contains(u['id']),
                            onChanged: (v) => update(() {
                              if (v == true) {
                                members.add(u['id'] as String);
                              } else {
                                members.remove(u['id']);
                              }
                            }),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    final text = name.text.trim();
    name.dispose();
    if (yes == true && text.isNotEmpty)
      await client.run(() => client.createConversation(text, members.toList()));
  }

  Future<void> invitation(Map<String, dynamic> model) async {
    await client.run(() async {
      final value = await client.api.map(
        '/api/meetings/${model['id']}/invitation',
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Meeting invitation'),
          content: SingleChildScrollView(
            child: SelectableText(value['text'].toString()),
          ),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(
                ClipboardData(text: value['text'].toString()),
              ),
              child: const Text('Copy invitation'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    });
  }

  Future<void> join(Map<String, dynamic> model) async {
    final secret = TextEditingController();
    final gate = await client.api
        .map('/api/meetings/${model['id']}/gate')
        .catchError((e) {
          client.error = '$e';
          client.changed();
          return <String, dynamic>{};
        });
    if (gate.isEmpty || !mounted) return;
    if (gate['status'] == 'passcode') {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Meeting passcode'),
          content: TextField(
            controller: secret,
            obscureText: true,
            autocorrect: false,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Join'),
            ),
          ],
        ),
      );
      if (yes != true) {
        secret.dispose();
        return;
      }
    }
    final value = secret.text;
    secret.clear();
    secret.dispose();
    await client.run(() => client.joinMember(model, value));
  }

  Future<void> schedule([Map<String, dynamic>? model]) async {
    if (client.selectedRoom == null && model == null) {
      client.error = 'Select a conversation in Chats before scheduling.';
      client.changed();
      return;
    }
    final name = TextEditingController(
      text: model?['title'] as String? ?? 'Group meeting',
    );
    var start = model == null
        ? DateTime.now().add(const Duration(hours: 1))
        : DateTime.parse(model['start'] as String).toLocal();
    var duration = model == null
        ? 60
        : DateTime.parse(model['end'] as String).difference(start).inMinutes;
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          title: Text(model == null ? 'Schedule meeting' : 'Modify meeting'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  maxLength: 120,
                  decoration: const InputDecoration(labelText: 'Meeting name'),
                ),
                ListTile(
                  title: const Text('Date and time'),
                  subtitle: Text(labelTime(start)),
                  trailing: const Icon(Icons.calendar_month),
                  onTap: () async {
                    final date = await showDatePicker(
                      context: c,
                      initialDate: start,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (date == null || !c.mounted) return;
                    final time = await showTimePicker(
                      context: c,
                      initialTime: TimeOfDay.fromDateTime(start),
                    );
                    if (time != null)
                      update(
                        () => start = DateTime(
                          date.year,
                          date.month,
                          date.day,
                          time.hour,
                          time.minute,
                        ),
                      );
                  },
                ),
                DropdownButtonFormField<int>(
                  initialValue: [15, 30, 60, 90, 120].contains(duration)
                      ? duration
                      : 60,
                  decoration: const InputDecoration(labelText: 'Duration'),
                  items: [15, 30, 60, 90, 120]
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text('$v minutes'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => duration = v ?? 60,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Uses your device timezone. The server generates the meeting ID and passcode.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final title = name.text.trim();
    name.dispose();
    if (yes == true && title.isNotEmpty)
      await client.run(() async {
        if (model == null) {
          await client.createMeeting(
            title,
            start,
            start.add(Duration(minutes: duration)),
          );
        } else {
          await client.modifyMeeting(
            model,
            title,
            start,
            start.add(Duration(minutes: duration)),
          );
        }
      });
  }
}

class ChatPane extends StatefulWidget {
  final NexClient client;
  const ChatPane({required this.client, super.key});
  @override
  State<ChatPane> createState() => _ChatPaneState();
}

class _ChatPaneState extends State<ChatPane> {
  final composer = TextEditingController();
  @override
  void dispose() {
    composer.clear();
    composer.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChatPane oldWidget) {
    super.didUpdateWidget(oldWidget);
  }

  @override
  Widget build(BuildContext context) {
    final client = widget.client, room = client.selectedRoom;
    return Column(
      children: [
        ListTile(
          leading: Scaffold.maybeOf(context)?.hasDrawer == true
              ? Builder(
                  builder: (c) => IconButton(
                    tooltip: 'Conversations',
                    icon: const Icon(Icons.menu),
                    onPressed: () => Scaffold.of(c).openDrawer(),
                  ),
                )
              : const Icon(Icons.lock_outline),
          title: Text(
            room?['name']?.toString() ?? 'Choose a conversation',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: room == null
              ? null
              : PopupMenuButton<String>(
                  tooltip: 'Conversation actions',
                  onSelected: (value) => client.run(() async {
                    if (value == 'meet') {
                      final now = DateTime.now();
                      final model = await client.createMeeting(
                        'Group meeting',
                        now,
                        now.add(const Duration(hours: 1)),
                      );
                      await client.joinMember(model, '');
                    }
                    if (value == 'delete') {
                      final plan = await client.api.map(
                        '/api/rooms/${room['id']}/deletion',
                      );
                      if (!context.mounted) return;
                      final typed = TextEditingController();
                      final yes = await showDialog<bool>(
                        context: context,
                        builder: (d) => AlertDialog(
                          title: Text('Delete ${plan['name']}?'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Remove access for ${plan['members']} members and cancel ${plan['meetings']} associated meetings. Export needed meeting records first. Group messages/files remain stored without member access.',
                              ),
                              TextField(
                                controller: typed,
                                decoration: const InputDecoration(
                                  labelText: 'Type the exact group name',
                                ),
                              ),
                            ],
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(d, false),
                              child: const Text('Keep group'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(d, true),
                              child: const Text('Delete group'),
                            ),
                          ],
                        ),
                      );
                      final entered = typed.text;
                      typed.dispose();
                      if (yes == true) {
                        if (entered != plan['name'])
                          throw const ApiError(
                            400,
                            'Group name did not match. No changes made.',
                          );
                        await client.deleteGroup(plan);
                      }
                    }
                  }),
                  itemBuilder: (_) => [
                    if (!client.inCall && room['kind'] != 'breakout')
                      const PopupMenuItem(
                        value: 'meet',
                        child: Text('Meet now'),
                      ),
                    if (client.capabilities['group_deletion'] == 1 &&
                        room['kind'] == 'channel' &&
                        room['id'] != 'general' &&
                        (room['owner'] == client.me?['id'] ||
                            client.me?['admin'] == true ||
                            client.me?['admin'] == 1))
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete group'),
                      ),
                  ],
                ),
          subtitle: Text(
            room?['id'] == 'general'
                ? 'Shared with all workspace members'
                : 'Private conversation · Members only',
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: client.messages.length,
            itemBuilder: (_, i) {
              final m = client.messages[i];
              final own = m['user_id'] == client.me?['id'];
              final deleted = m['deleted'] == true;
              return Align(
                alignment: own ? Alignment.centerRight : Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Card(
                    color: own
                        ? Theme.of(context).colorScheme.primaryContainer
                        : null,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  m['name'].toString(),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              if (own && !deleted)
                                PopupMenuButton<String>(
                                  onSelected: (v) async {
                                    if (v == 'delete' &&
                                        await confirm(
                                          context,
                                          'Delete message?',
                                          'Delete this message from the conversation?',
                                        ))
                                      await client.run(
                                        () => client.deleteMessage(
                                          m['id'] as String,
                                          m['revision'] as int? ?? 0,
                                        ),
                                      );
                                    if (v == 'edit' && mounted) {
                                      final text = TextEditingController(
                                        text: m['body'] as String? ?? '',
                                      );
                                      final yes = await showDialog<bool>(
                                        context: context,
                                        builder: (c) => AlertDialog(
                                          title: const Text('Edit message'),
                                          content: TextField(
                                            controller: text,
                                            maxLines: 5,
                                            maxLength: 8000,
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(c, false),
                                              child: const Text('Cancel'),
                                            ),
                                            FilledButton(
                                              onPressed: () =>
                                                  Navigator.pop(c, true),
                                              child: const Text('Save'),
                                            ),
                                          ],
                                        ),
                                      );
                                      final value = text.text;
                                      text.dispose();
                                      if (yes == true)
                                        await client.run(
                                          () => client.editMessage(
                                            m['id'] as String,
                                            value,
                                            m['revision'] as int? ?? 0,
                                          ),
                                        );
                                    }
                                  },
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text('Edit'),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text('Delete'),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                          SelectableText(
                            deleted ? 'Message deleted' : m['body'].toString(),
                          ),
                          if ((m['attachments'] as List? ?? []).isNotEmpty)
                            Text(
                              'Attachments: ${(m['attachments'] as List).map((a) => a['name']).join(', ')}\nOpen the web workspace to view or download attachments.',
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: composer,
                  minLines: 1,
                  maxLines: 4,
                  maxLength: 8000,
                  decoration: const InputDecoration(
                    hintText: 'Write a private message…',
                    border: OutlineInputBorder(),
                    counterText: '',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                tooltip: 'Send message',
                onPressed: room == null || client.busy
                    ? null
                    : () => client.run(() async {
                        final text = composer.text;
                        await client.sendMessage(text);
                        if (composer.text == text) composer.clear();
                      }),
                icon: const Icon(Icons.send),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class MeetingPage extends StatefulWidget {
  final NexClient client;
  const MeetingPage({required this.client, super.key});
  @override
  State<MeetingPage> createState() => _MeetingPageState();
}

class _MeetingPageState extends State<MeetingPage> {
  NexClient get c => widget.client;
  bool showChat = false;
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) async {
      if (!didPop &&
          await confirm(
            context,
            'Leave meeting?',
            'Your camera, microphone and screen sharing will stop.',
          ))
        await c.leave();
    },
    child: Scaffold(
      backgroundColor: const Color(0xff111a25),
      appBar: AppBar(
        backgroundColor: const Color(0xff172936),
        foregroundColor: Colors.white,
        title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (!c.isGuest)
            IconButton(
              tooltip: 'Meeting chat',
              icon: const Icon(Icons.chat_outlined),
              onPressed: () => setState(() => showChat = !showChat),
            ),
          IconButton(
            tooltip: 'Participants',
            icon: const Icon(Icons.people_outline),
            onPressed: roster,
          ),
          IconButton(
            tooltip: 'Version and meeting information',
            icon: const Icon(Icons.info_outline),
            onPressed: () => showAboutDialog(
              context: context,
              applicationName: 'NexChat',
              applicationVersion: '$nativeVersion native preview',
              children: [
                Text(
                  'Server ${c.capabilities['version'] ?? ''}\n${c.api.origin}\nMeeting: ${c.title}',
                ),
              ],
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            StatusStrip(c),
            if (c.waitingGuests.isNotEmpty)
              Material(
                color: Colors.amber.shade100,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      Text(
                        '${c.waitingGuests.first['name']} is waiting to join',
                      ),
                      FilledButton(
                        onPressed: () => c.run(
                          () => c.decideGuest(
                            c.waitingGuests.first['id'] as String,
                            true,
                          ),
                        ),
                        child: const Text('Admit'),
                      ),
                      TextButton(
                        onPressed: () => c.run(
                          () => c.decideGuest(
                            c.waitingGuests.first['id'] as String,
                            false,
                          ),
                        ),
                        child: const Text('Deny'),
                      ),
                    ],
                  ),
                ),
              ),
            if (!c.connected)
              Padding(
                padding: const EdgeInsets.all(10),
                child: FilledButton.icon(
                  onPressed: c.busy ? null : () => c.run(c.connect),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reconnect meeting'),
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => Row(
                  children: [
                    Expanded(child: videoGrid(box.maxWidth)),
                    if (showChat && !c.isGuest)
                      SizedBox(
                        width: box.maxWidth > 900 ? 340 : box.maxWidth * .65,
                        child: ColoredBox(
                          color: Theme.of(context).colorScheme.surface,
                          child: ChatPane(
                            key: ValueKey(
                              '${c.me?['id']}:${c.selectedRoom?['id']}',
                            ),
                            client: c,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Material(
              color: const Color(0xff172936),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        control(
                          'Microphone',
                          c.call?.localParticipant?.isMicrophoneEnabled() ??
                              false,
                          Icons.mic,
                          Icons.mic_off,
                          () => c.run(c.toggleMic),
                        ),
                        control(
                          'Camera',
                          c.call?.localParticipant?.isCameraEnabled() ?? false,
                          Icons.videocam,
                          Icons.videocam_off,
                          () => c.run(c.toggleCamera),
                        ),
                        control(
                          'Screen sharing',
                          c.call?.localParticipant?.isScreenShareEnabled() ??
                              false,
                          Icons.stop_screen_share,
                          Icons.screen_share,
                          share,
                        ),
                        IconButton.filledTonal(
                          tooltip: 'More call options',
                          onPressed: () => showCallMore(context, c),
                          icon: const Icon(Icons.more_horiz),
                        ),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.red.shade700,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () async {
                            try {
                              await c.leave();
                            } catch (e) {
                              c.error = '$e';
                              c.changed();
                            }
                          },
                          icon: const Icon(Icons.call_end),
                          label: const Text('Leave'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  Widget control(
    String name,
    bool on,
    IconData active,
    IconData off,
    VoidCallback fn,
  ) => IconButton.filledTonal(
    tooltip: '$name ${on ? 'on' : 'off'}',
    onPressed: c.busy || !c.connected || c.receiveOnly ? null : fn,
    icon: Icon(on ? active : off),
    isSelected: on,
  );
  Widget videoGrid(double width) {
    final cells = <(lk.Participant, lk.VideoTrack?, bool)>[];
    for (final p in c.participants) {
      final pub = p.getTrackPublicationBySource(
        lk.TrackSource.screenShareVideo,
      );
      if (pub?.track is lk.VideoTrack)
        cells.insert(0, (p, pub!.track as lk.VideoTrack, true));
    }
    for (final p in c.participants) {
      final pub = p.getTrackPublicationBySource(lk.TrackSource.camera);
      cells.add((
        p,
        pub?.track is lk.VideoTrack && !pub!.muted
            ? pub.track as lk.VideoTrack
            : null,
        false,
      ));
    }
    if (cells.isEmpty)
      return const Center(
        child: Text(
          'Connecting to meeting…',
          style: TextStyle(color: Colors.white),
        ),
      );
    return GridView.builder(
      padding: const EdgeInsets.all(10),
      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: cells.length == 1 ? 2000 : 600,
        childAspectRatio: 16 / 10,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
      ),
      itemCount: cells.length,
      itemBuilder: (_, i) {
        final (p, track, screen) = cells[i];
        final local = p == c.call?.localParticipant;
        return Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xff263d4c),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: p.isSpeaking ? Colors.tealAccent : Colors.transparent,
              width: 2,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (track != null && !(screen && local))
                lk.VideoTrackRenderer(
                  track,
                  fit: screen ? lk.VideoViewFit.contain : lk.VideoViewFit.cover,
                )
              else
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 32,
                        child: Text(
                          initials(p.name.isEmpty ? p.identity : p.name),
                        ),
                      ),
                      if (screen && local)
                        const Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            'You are sharing. Preview hidden to prevent the mirror effect.',
                            style: TextStyle(color: Colors.white),
                            textAlign: TextAlign.center,
                          ),
                        ),
                    ],
                  ),
                ),
              Positioned(
                left: 8,
                bottom: 8,
                right: 8,
                child: Row(
                  children: [
                    Icon(
                      p.isMicrophoneEnabled() ? Icons.mic : Icons.mic_off,
                      color: Colors.white,
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${p.name.isEmpty ? p.identity : p.name}${local ? ' · You' : ''}${screen ? ' · Screen' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          backgroundColor: Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> share() async {
    if (c.call?.localParticipant?.isScreenShareEnabled() ?? false) {
      await c.run(c.stopShare);
      return;
    }
    if (Platform.isAndroid) {
      await c.run(c.startShare);
      return;
    }
    try {
      final sources = await c.sources();
      if (!mounted) return;
      if (sources.isEmpty)
        throw const ApiError(
          400,
          'No shareable sources. Check screen-recording permissions or your Linux desktop capture/portal support.',
        );
      final id = await showDialog<String>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Choose a screen or window'),
          content: SizedBox(
            width: 520,
            height: 380,
            child: ListView(
              children: sources
                  .map(
                    (s) => ListTile(
                      leading: const Icon(Icons.desktop_windows),
                      title: Text(s.name),
                      onTap: () => Navigator.pop(d, s.id),
                    ),
                  )
                  .toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(d),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
      if (id != null) await c.run(() => c.startShare(sourceId: id));
    } catch (e) {
      c.error = '$e';
      c.changed();
    }
  }

  void roster() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => AnimatedBuilder(
      animation: c,
      builder: (_, __) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: Column(
            children: [
              const ListTile(title: Text('Meeting participants')),
              if (c.guestPolicy['host'] == true)
                SwitchListTile(
                  title: const Text('Allow guest requests'),
                  subtitle: const Text('Guests still require host admission.'),
                  value:
                      c.guestPolicy['enabled'] == 1 ||
                      c.guestPolicy['enabled'] == true,
                  onChanged: c.busy
                      ? null
                      : (value) => c.run(() => c.allowGuests(value)),
                ),
              Expanded(
                child: ListView(
                  children: c.participants
                      .map(
                        (p) => ListTile(
                          leading: CircleAvatar(
                            child: Text(
                              initials(p.name.isEmpty ? p.identity : p.name),
                            ),
                          ),
                          title: Text(p.name.isEmpty ? p.identity : p.name),
                          subtitle: Text(
                            p.isMicrophoneEnabled()
                                ? 'Microphone on'
                                : 'Microphone off',
                          ),
                          trailing:
                              c.canModerate &&
                                  p != c.call?.localParticipant &&
                                  c.capabilities['mic_control'] == 1
                              ? IconButton(
                                  tooltip: p.isMicrophoneEnabled()
                                      ? 'Mute participant'
                                      : 'Unmute opted-in participant',
                                  icon: Icon(
                                    p.isMicrophoneEnabled()
                                        ? Icons.mic_off
                                        : Icons.mic,
                                  ),
                                  onPressed: () => c.run(
                                    () => c.moderate(
                                      p.identity,
                                      !p.isMicrophoneEnabled(),
                                    ),
                                  ),
                                )
                              : null,
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
