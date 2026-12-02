import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'api.dart';
import 'package:path_provider/path_provider.dart';

const nativeVersion = '0.4.11';
const defaultServer = String.fromEnvironment(
  'NEXCHAT_ORIGIN',
  defaultValue: 'https://www.nexchat.nexsights.co',
);
const mediaHost = String.fromEnvironment(
  'NEXCHAT_MEDIA_HOST',
  defaultValue: 'meet-media.nexsights.co',
);
const captureBridge = MethodChannel('co.nexsights.nexchat/capture');

class NexClient extends ChangeNotifier {
  final NexApi api;
  final String deviceId = newDeviceId();
  Map<String, dynamic>? companion, sourceHandoff;
  bool companionAudio = false;
  EventsListener<RoomEvent>? _roomEvents;
  bool get receiveOnly => companion != null;
  static String newDeviceId() {
    final b = List.generate(16, (_) => Random.secure().nextInt(256));
    b[6] = (b[6] & 15) | 64;
    b[8] = (b[8] & 63) | 128;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Map<String, dynamic>? me, guest, meeting, selectedRoom;
  Map<String, dynamic> capabilities = {}, collaboration = {}, guestPolicy = {};
  List<Map<String, dynamic>> rooms = [],
      users = [],
      meetings = [],
      messages = [],
      waitingGuests = [];
  Room? call;
  String error = '', notice = '', guestStatus = '', pendingMeeting = '';
  bool busy = false,
      shareAudio = true,
      micPermission = false,
      foreground = false;
  bool _polling = false, _closed = false, _mediaBusy = false;
  bool appActive = true;
  final String _presenceId = _newInstance();
  int _epoch = 0, _pollCount = 0, _captureEpoch = 0;
  String _instance = _newInstance();
  DateTime _renewAt = DateTime.fromMillisecondsSinceEpoch(0);
  final Set<String> _seenMic = {};
  late final Timer _timer;
  static String _newInstance() => base64Url
      .encode(List.generate(24, (_) => Random.secure().nextInt(256)))
      .replaceAll('=', '');
  NexClient(this.api) {
    api.deviceId = deviceId;
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => poll());
    if (Platform.isAndroid)
      captureBridge.setMethodCallHandler((method) async {
        if (method.method == 'stopScreenShare') await stopShare();
      });
  }
  bool get isGuest => guest != null;
  bool get signedIn => me != null;
  bool get inCall => call != null;
  bool get connected => call?.connectionState == ConnectionState.connected;
  String get title => meeting?['title'] as String? ?? 'NexChat';
  String get selfName =>
      (me?['name'] ?? guest?['guest']?['name'] ?? 'You').toString();
  String get prefix =>
      isGuest ? '/api/guest' : '/api/meetings/${meeting!['id']}';
  bool get canModerate =>
      !isGuest &&
      (collaboration['can_manage'] == true ||
          collaboration['can_moderate_mic'] == true);
  List<Participant> get participants => call == null
      ? []
      : [
          if (call!.localParticipant != null) call!.localParticipant!,
          ...call!.remoteParticipants.values,
        ];
  void changed() {
    if (!_closed) notifyListeners();
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) return;
    busy = true;
    error = '';
    changed();
    try {
      await work();
    } catch (e) {
      error = e.toString();
    } finally {
      busy = false;
      changed();
    }
  }

  Future<void> checkVersion() async {
    capabilities = await api.map('/api/version');
    if (capabilities['service'] != 'NexChat')
      throw const ApiError(502, 'This address is not a NexChat server.');
  }

  Future<void> signIn(String email, String password) async {
    await reset();
    await checkVersion();
    final epoch = _epoch, person = await api.signIn(email, password);
    if (epoch != _epoch) return;
    me = person;
    await api.call(
      '/api/presence/heartbeat',
      method: 'POST',
      body: {'tab_id': _presenceId, 'active': true},
    );
    users = await api.list('/api/users');
    await refreshWorkspace();
    await _restoreResume();
    if (rooms.isNotEmpty)
      await selectRoom(
        rooms.firstWhere(
              (r) => r['id'] == 'general',
              orElse: () => rooms.first,
            )['id']
            as String,
      );
    changed();
  }

  Future<void> refreshWorkspace() async {
    if (!signedIn) return;
    final epoch = _epoch,
        result = await Future.wait([
          api.list('/api/rooms'),
          api.list('/api/meetings'),
        ]);
    if (epoch != _epoch || !signedIn) return;
    rooms = result[0];
    meetings = result[1];
    if (selectedRoom != null &&
        !rooms.any((r) => r['id'] == selectedRoom!['id'])) {
      selectedRoom = null;
      messages = [];
      if (meeting != null && !meetings.any((m) => m['id'] == meeting!['id']))
        await leave();
    }
  }

  Future<void> selectRoom(String id) async {
    final row = rooms.where((r) => r['id'] == id).firstOrNull;
    if (row == null) return;
    selectedRoom = row;
    messages = [];
    changed();
    await loadMessages();
  }

  Future<void> loadMessages() async {
    if (!signedIn || selectedRoom == null) return;
    final id = selectedRoom!['id'], epoch = _epoch;
    final result = await api.list('/api/rooms/$id/messages');
    if (epoch == _epoch && selectedRoom?['id'] == id && signedIn) {
      messages = result;
      changed();
    }
  }

  Future<void> sendMessage(String text) async {
    final id = selectedRoom?['id'];
    if (id == null || text.trim().isEmpty) return;
    await api.call(
      '/api/rooms/$id/messages',
      method: 'POST',
      body: {'body': text, 'client_id': _newInstance()},
    );
    await loadMessages();
  }

  Future<void> editMessage(String id, String text, int revision) async {
    await api.call(
      '/api/messages/$id',
      method: 'PATCH',
      body: {'body': text, 'expected_revision': revision},
    );
    await loadMessages();
  }

  Future<void> deleteMessage(String id, int revision) async {
    await api.call(
      '/api/messages/$id',
      method: 'DELETE',
      body: {'expected_revision': revision},
    );
    await loadMessages();
  }

  Future<void> createConversation(
    String name,
    List<String> members, {
    bool direct = false,
  }) async {
    final row = await api.map(
      '/api/rooms',
      method: 'POST',
      body: {
        'name': name,
        'kind': direct ? 'direct' : 'channel',
        'members': members,
      },
    );
    await refreshWorkspace();
    await selectRoom(row['id'] as String);
  }

  Future<Map<String, dynamic>> createMeeting(
    String title,
    DateTime start,
    DateTime end,
  ) async {
    if (selectedRoom == null)
      throw const ApiError(400, 'Select a conversation first.');
    final created = await api.map(
      '/api/meetings',
      method: 'POST',
      body: {
        'room_id': selectedRoom!['id'],
        'title': title,
        'start': start.toUtc().toIso8601String(),
        'end': end.toUtc().toIso8601String(),
        'description': '',
      },
    );
    await refreshWorkspace();
    changed();
    return meetings.firstWhere((m) => m['id'] == created['id']);
  }

  Future<void> modifyMeeting(
    Map<String, dynamic> model,
    String name,
    DateTime start,
    DateTime end,
  ) async {
    final id = model['id'];
    final detail = await api.map('/api/meetings/$id/schedule');
    await api.call(
      '/api/meetings/$id/schedule',
      method: 'PATCH',
      body: {
        'room_id': model['room_id'],
        'title': name,
        'start': start.toUtc().toIso8601String(),
        'end': end.toUtc().toIso8601String(),
        'description': model['description'] ?? '',
        'revision': detail['revision'],
        'guest_invites': detail['guest_enabled'],
        'guest_emails': (detail['guests'] as List)
            .map((r) => r['email'])
            .toList(),
        'attendees': (detail['responses'] as List)
            .map((r) => r['user_id'])
            .toList(),
      },
    );
    await refreshWorkspace();
    changed();
  }

  Future<void> deleteMeeting(String id) async {
    await api.call('/api/meetings/$id', method: 'DELETE');
    await refreshWorkspace();
    changed();
  }

  Future<void> joinMember(Map<String, dynamic> model, String passcode) async {
    if (call != null)
      throw const ApiError(409, 'Leave the current meeting first.');
    final gate = await api.map(
      '/api/meetings/${model['id']}/gate',
      method: 'POST',
      body: {'passcode': passcode},
    );
    final status = gate['status'];
    if (status == 'waiting') {
      meeting = model;
      pendingMeeting = model['id'] as String;
      notice = 'Waiting for the host. Microphone and camera are off.';
      changed();
      return;
    }
    if (status != 'admitted') throw ApiError(403, 'Meeting access: $status');
    meeting = model;
    if (selectedRoom?['id'] != model['room_id'])
      await selectRoom(model['room_id'] as String);
    await connect();
  }

  Future<void> requestGuest(String code, String name, String passcode) async {
    await reset();
    await checkVersion();
    await api.call(
      '/api/guest/request',
      method: 'POST',
      body: {
        'meeting_id': code.trim(),
        'name': name.trim(),
        'passcode': passcode,
      },
    );
    guest = await api.guestSession();
    guestStatus = guest!['status'] as String;
    meeting = Map<String, dynamic>.from(guest!['meeting'] as Map);
    notice =
        'Waiting for the organizer to admit you. Microphone and camera are off.';
    changed();
  }

  Future<void> connect([Map<String, dynamic>? staged]) async {
    if (meeting == null) return;
    final epoch = _epoch, requestedMeeting = meeting!['id'];
    final credentials =
        staged ??
        await api.map(
          receiveOnly
              ? '/api/device-handoffs/${companion!['id']}/reconnect'
              : isGuest
              ? '/api/guest/token'
              : '/api/meetings/${meeting!['id']}/token',
          method: 'POST',
        );
    if (epoch != _epoch || meeting?['id'] != requestedMeeting) return;
    final url = NexApi.validateMedia(credentials['url'] as String, mediaHost);
    if (call != null) await _releaseMedia();
    final room = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: true,
        dynacast: true,
        defaultCameraCaptureOptions: CameraCaptureOptions(
          params: VideoParametersPresets.h720_169,
        ),
        defaultAudioCaptureOptions: AudioCaptureOptions(),
      ),
    );
    try {
      await room.connect(
        url.toString(),
        credentials['token'] as String,
        connectOptions: ConnectOptions(autoSubscribe: !receiveOnly),
      );
      if (epoch != _epoch || meeting?['id'] != requestedMeeting) {
        await room.disconnect();
        await room.dispose();
        return;
      }
      call = room;
      pendingMeeting = '';
      micPermission = false;
      _instance = _newInstance();
      _seenMic.clear();
      room.addListener(_onRoom);
      _roomEvents = room.createListener()
        ..on<RoomDisconnectedEvent>((e) {
          if ([
            DisconnectReason.duplicateIdentity,
            DisconnectReason.participantRemoved,
            DisconnectReason.roomDeleted,
          ].contains(e.reason)) {
            unawaited(
              leave().then((_) {
                notice = e.reason == DisconnectReason.duplicateIdentity
                    ? 'Call moved to another device.'
                    : 'Meeting ended or your access was removed.';
                changed();
              }),
            );
          }
        });
      if (!isGuest && !receiveOnly) await _saveResume();
      notice = 'Joined with microphone and camera off.';
      changed();
    } catch (_) {
      await room.disconnect();
      await room.dispose();
      rethrow;
    }
  }

  Future<Map<String, dynamic>> createDeviceHandoff(String mode) async {
    if (!signedIn || !connected || receiveOnly)
      throw const ApiError(409, 'Join as the primary device first.');
    sourceHandoff = await api.map(
      '/api/meetings/${meeting!['id']}/devices/handoffs',
      method: 'POST',
      body: {
        'mode': mode,
        'device_id': deviceId,
        'label': Platform.isAndroid || Platform.isIOS
            ? 'NexChat mobile'
            : 'NexChat desktop',
      },
    );
    changed();
    return sourceHandoff!;
  }

  Future<void> joinCompanion(String code) async {
    if (!signedIn || inCall)
      throw const ApiError(409, 'Sign in and leave the current call first.');
    final data = await api.map(
      '/api/device-handoffs/claim',
      method: 'POST',
      body: {
        'code': code,
        'device_id': deviceId,
        'label': const bool.fromEnvironment('NEXCHAT_TV')
            ? 'NexChat TV'
            : 'NexChat companion',
      },
    );
    companion = data;
    meeting = Map<String, dynamic>.from(data['meeting'] as Map);
    companionAudio = false;
    try {
      await connect(data);
      await setCompanionAudio(false);
    } catch (_) {
      try {
        await api.call(
          '/api/device-handoffs/${data['id']}/cancel',
          method: 'POST',
        );
      } catch (_) {}
      try {
        await _releaseMedia();
      } catch (_) {}
      companion = null;
      meeting = null;
      companionAudio = false;
      rethrow;
    }
  }

  Future<void> setCompanionAudio(bool value) async {
    companionAudio = value;
    if (call != null)
      for (final p in call!.remoteParticipants.values) {
        for (final pub in p.videoTrackPublications) {
          await pub.subscribe();
        }
        for (final pub in p.audioTrackPublications) {
          if (value) {
            await pub.subscribe();
          } else {
            await pub.unsubscribe();
          }
        }
      }
    changed();
  }

  Future<void> transferHere() async {
    if (companion == null || !connected)
      throw const ApiError(409, 'Connect a companion first.');
    final previous = companion!, id = previous['id'];
    final credentials = await api.map(
      '/api/device-handoffs/$id/activate',
      method: 'POST',
    );
    companion = null;
    try {
      await connect(credentials);
      await api.call('/api/device-handoffs/$id/complete', method: 'POST');
      notice = 'Call transferred. Camera and microphone are off.';
    } catch (_) {
      if (!connected) companion = previous;
      rethrow;
    }
    changed();
  }

  Future<void> endForEveryone() async {
    if (!connected || !signedIn || collaboration['can_manage'] != true)
      throw const ApiError(403, 'Current host or presenter required.');
    await api.call('/api/meetings/${meeting!['id']}/end', method: 'POST');
    await leave();
    await refreshWorkspace();
    notice = 'Call ended for everyone.';
    changed();
  }

  Future<File?> _resumeFile() async {
    if (me == null) return null;
    try {
      final d = await getApplicationSupportDirectory();
      await d.create(recursive: true);
      return File(
        '${d.path}/resume-${Uri.encodeComponent(api.origin.host)}-${Uri.encodeComponent(me!['id'] as String)}.json',
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveResume() async {
    if (meeting == null) return;
    try {
      final f = await _resumeFile();
      await f?.writeAsString(
        jsonEncode({
          'meeting': meeting!['id'],
          'at': DateTime.now().millisecondsSinceEpoch,
        }),
        flush: true,
      );
    } catch (_) {}
  }

  Future<void> _clearResume() async {
    try {
      final f = await _resumeFile();
      if (f != null && await f.exists()) await f.delete();
    } catch (_) {}
  }

  Future<void> _restoreResume() async {
    try {
      final f = await _resumeFile();
      if (f == null || !await f.exists()) return;
      final r = jsonDecode(await f.readAsString()) as Map;
      final elapsed = DateTime.now().millisecondsSinceEpoch - (r['at'] as int);
      if (elapsed < 0 || elapsed > 12 * 3600000) {
        await f.delete();
        return;
      }
      final mid = r['meeting'] as String,
          found = meetings.where((m) => m['id'] == r['meeting']).toList();
      if (found.isEmpty) {
        await f.delete();
        return;
      }
      final gate = await api.map('/api/meetings/$mid/gate');
      if (gate['status'] == 'admitted') {
        meeting = found.first;
        pendingMeeting = mid;
        notice =
            'Your previous call is available. Join meeting to resume with camera and microphone off.';
      } else if (['ended', 'denied', 'removed'].contains(gate['status'])) {
        await f.delete();
      }
    } catch (_) {}
  }

  void _onRoom() {
    if (foreground &&
        !_mediaBusy &&
        !(call?.localParticipant?.isScreenShareEnabled() ?? false))
      unawaited(_stopForeground());
    changed();
  }

  Future<void> toggleMic() async {
    if (receiveOnly)
      throw const ApiError(
        403,
        'Companion devices receive only. Transfer the call here to publish.',
      );
    if (!connected || _mediaBusy) return;
    _mediaBusy = true;
    try {
      final current = call!, epoch = _epoch;
      final on = current.localParticipant!.isMicrophoneEnabled();
      if (on && micPermission) await allowMicControl(false);
      await current.localParticipant!.setMicrophoneEnabled(!on);
      if (call != current || epoch != _epoch) {
        try {
          await current.localParticipant?.setMicrophoneEnabled(false);
        } catch (_) {}
        return;
      }
      if (foreground && Platform.isAndroid)
        await captureBridge
            .invokeMethod('startForeground')
            .timeout(const Duration(seconds: 10));
    } finally {
      _mediaBusy = false;
      changed();
    }
  }

  Future<void> toggleCamera() async {
    if (receiveOnly)
      throw const ApiError(
        403,
        'Companion devices receive only. Transfer the call here to publish.',
      );
    if (!connected || _mediaBusy) return;
    _mediaBusy = true;
    try {
      final current = call!, epoch = _epoch;
      await current.localParticipant!.setCameraEnabled(
        !current.localParticipant!.isCameraEnabled(),
      );
      if (call != current || epoch != _epoch) {
        try {
          await current.localParticipant?.setCameraEnabled(false);
        } catch (_) {}
        return;
      }
    } finally {
      _mediaBusy = false;
      changed();
    }
  }

  Future<List<rtc.DesktopCapturerSource>> sources() => rtc.desktopCapturer
      .getSources(types: [rtc.SourceType.Screen, rtc.SourceType.Window]);

  Future<void> startShare({String? sourceId}) async {
    if (receiveOnly)
      throw const ApiError(403, 'Companion devices cannot publish.');
    if (Platform.isIOS)
      throw const ApiError(
        400,
        'Full-device iPhone/iPad sharing needs a ReplayKit broadcast extension, which is not included in this preview.',
      );
    if (!connected || _mediaBusy) return;
    if (Platform.isIOS)
      throw const ApiError(
        400,
        'Full-device iPad/iPhone capture needs the iOS broadcast extension. It is not part of this Android/desktop release.',
      );
    final current = call!;
    final ticket = ++_captureEpoch;
    _mediaBusy = true;
    try {
      if (Platform.isAndroid) {
        if (!await rtc.Helper.requestCapturePermission())
          throw const ApiError(403, 'Screen capture permission was declined.');
        await captureBridge
            .invokeMethod('startForeground')
            .timeout(const Duration(seconds: 10));
        foreground = true;
      }
      if (ticket != _captureEpoch ||
          call != current ||
          current.connectionState != ConnectionState.connected)
        throw const ApiError(409, 'Meeting changed before sharing started.');
      await current.localParticipant!.setScreenShareEnabled(
        true,
        captureScreenAudio: shareAudio,
        screenShareCaptureOptions: ScreenShareCaptureOptions(
          sourceId: sourceId,
          captureScreenAudio: shareAudio,
          maxFrameRate: 15,
        ),
      );
      if (ticket != _captureEpoch || call != current) {
        await current.localParticipant!.setScreenShareEnabled(false);
        return;
      }
      final hasAudio = current.localParticipant!.isScreenShareAudioEnabled();
      notice = shareAudio && !hasAudio
          ? 'Screen shared. No device-audio track was supplied; microphone narration remains available.'
          : 'Screen sharing is on.';
    } catch (_) {
      await _stopForeground();
      rethrow;
    } finally {
      _mediaBusy = false;
      changed();
    }
  }

  Future<void> stopShare() async {
    _captureEpoch++;
    try {
      await call?.localParticipant?.setScreenShareEnabled(false);
    } finally {
      await _stopForeground();
      changed();
    }
  }

  Future<void> _stopForeground() async {
    if (!foreground) return;
    foreground = false;
    if (Platform.isAndroid) {
      try {
        await captureBridge.invokeMethod('stopForeground');
      } catch (_) {}
    }
  }

  Future<void> allowMicControl(bool value) async {
    if (!connected || capabilities['mic_control'] != 1) return;
    final current = call, epoch = _epoch, instance = _instance, path = prefix;
    if (value) {
      final stream = await rtc.navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': false,
      });
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
    }
    if (call != current || epoch != _epoch)
      throw const ApiError(
        409,
        'Meeting changed before microphone permission was saved.',
      );
    await api.call(
      '$path/microphone',
      method: 'POST',
      body: {'instance': instance, 'enabled': value},
    );
    if (call != current || epoch != _epoch) return;
    micPermission = value;
    _renewAt = DateTime.now().add(const Duration(seconds: 10));
    changed();
  }

  Future<void> moderate(String uid, bool enabled) async {
    await api.call(
      '/api/meetings/${meeting!['id']}/microphone/$uid',
      method: 'POST',
      body: {'enabled': enabled},
    );
    notice = enabled
        ? 'Unmute command sent to an opted-in device.'
        : 'Microphone mute sent.';
    changed();
  }

  Future<void> allowGuests(bool enabled) async {
    final id = meeting!['id'];
    final policy = await api.map('/api/meetings/$id/guest-policy');
    await api.call(
      '/api/meetings/$id/guest-policy',
      method: 'PUT',
      body: {'enabled': enabled, 'revision': policy['revision']},
    );
    guestPolicy = await api.map('/api/meetings/$id/guest-policy');
    changed();
  }

  Future<void> deleteGroup(Map<String, dynamic> plan) async {
    await api.call(
      '/api/rooms/${plan['room_id']}',
      method: 'DELETE',
      body: {'confirmation': plan['name'], 'revision': plan['revision']},
    );
    if (meeting?['room_id'] == plan['room_id']) await leave();
    await refreshWorkspace();
    messages = [];
    changed();
  }

  Future<void> decideGuest(String gid, bool admit) async {
    await api.call(
      '/api/meetings/${meeting!['id']}/guests/$gid',
      method: 'PUT',
      body: {'decision': admit ? 'admit' : 'deny'},
    );
    await poll();
  }

  Future<void> _micPoll() async {
    if (!connected || !micPermission) return;
    final current = call!, instance = _instance, path = prefix;
    if (DateTime.now().isAfter(_renewAt)) {
      await api.call(
        '$path/microphone',
        method: 'POST',
        body: {'instance': instance, 'enabled': true, 'renew': true},
      );
      _renewAt = DateTime.now().add(const Duration(seconds: 10));
    }
    final result = await api.map('$path/microphone?instance=$instance');
    if (!result['enabled']) {
      micPermission = false;
      return;
    }
    for (final raw in result['commands'] as List) {
      final command = raw as Map, id = command['id'] as String;
      if (!_seenMic.add(id) ||
          !micPermission ||
          call != current ||
          _instance != instance)
        continue;
      var status = 'failed';
      try {
        await current.localParticipant!.setMicrophoneEnabled(true);
        if (!micPermission || call != current || _instance != instance) {
          await current.localParticipant!.setMicrophoneEnabled(false);
          continue;
        }
        status = current.localParticipant!.isMicrophoneEnabled()
            ? 'completed'
            : 'failed';
        notice = '${command['requester_name']} turned your microphone on.';
      } catch (_) {
        notice = 'The microphone could not start. Check device permissions.';
      }
      await api.call(
        '$path/microphone-result/$id',
        method: 'POST',
        body: {'instance': instance, 'status': status},
      );
    }
  }

  Future<void> poll() async {
    if (_closed || _polling || busy) return;
    _polling = true;
    final epoch = _epoch;
    try {
      if (isGuest) {
        final next = await api.guestSession();
        if (epoch != _epoch || !isGuest) return;
        guest = next;
        guestStatus = next['status'] as String;
        if (['ended', 'denied', 'removed', 'left'].contains(guestStatus)) {
          await _releaseMedia();
          notice = 'Guest session $guestStatus';
        }
      } else if (signedIn) {
        if ((_pollCount + 1) % 5 == 0)
          await api.call(
            '/api/presence/heartbeat',
            method: 'POST',
            body: {'tab_id': _presenceId, 'active': appActive || connected},
          );
        if (++_pollCount % 2 == 0) await refreshWorkspace();
        await loadMessages();
        if (pendingMeeting.isNotEmpty) {
          final gate = await api.map('/api/meetings/$pendingMeeting/gate');
          if (gate['status'] == 'admitted')
            notice = 'Admitted. Tap Join meeting.';
          else if (['ended', 'denied', 'removed'].contains(gate['status'])) {
            notice = 'Meeting access: ${gate['status']}';
            pendingMeeting = '';
            meeting = null;
          }
        }
      }
      if (connected && receiveOnly) {
        await api.call(
          '/api/device-handoffs/${companion!['id']}/heartbeat',
          method: 'POST',
        );
        await setCompanionAudio(companionAudio);
      } else if (connected) {
        if (!isGuest) {
          collaboration = await api.map(
            '/api/meetings/${meeting!['id']}/collaboration',
          );
          final policy = await api.map(
            '/api/meetings/${meeting!['id']}/guest-policy',
          );
          guestPolicy = policy;
          if (policy['ended'] == true) {
            await leave();
            return;
          }
          waitingGuests = policy['host'] == true
              ? (policy['guests'] as List)
                    .map((r) => Map<String, dynamic>.from(r as Map))
                    .where((r) => r['status'] == 'pending')
                    .toList()
              : [];
        }
        try {
          await _micPoll();
        } catch (e) {
          micPermission = false;
          notice = 'Presenter microphone control stopped: $e';
        }
      }
    } on ApiError catch (e) {
      if (e.status == 401) {
        await reset();
        error =
            'Your session expired. Sign in or request guest admission again.';
      } else if (receiveOnly && [403, 404, 410].contains(e.status)) {
        await leave();
        notice = e.message;
      } else if (isGuest && [403, 404, 410].contains(e.status)) {
        await _releaseMedia();
        guestStatus = 'unavailable';
        notice = e.message;
      } else
        error = e.message;
    } catch (e) {
      error = 'Connection interrupted. Retry when online. $e';
    } finally {
      _polling = false;
      if (epoch == _epoch) changed();
    }
  }

  Future<void> _releaseMedia() async {
    _captureEpoch++;
    final old = call;
    await _roomEvents?.dispose();
    _roomEvents = null;
    call = null;
    micPermission = false;
    collaboration = {};
    guestPolicy = {};
    waitingGuests = [];
    if (old != null) {
      old.removeListener(_onRoom);
      try {
        await old.localParticipant?.setScreenShareEnabled(false);
      } catch (_) {}
      try {
        await old.localParticipant?.setMicrophoneEnabled(false);
      } catch (_) {}
      try {
        await old.localParticipant?.setCameraEnabled(false);
      } catch (_) {}
      await old.disconnect();
      await old.dispose();
    }
    await _stopForeground();
  }

  Future<void> leave() async {
    await _clearResume();
    final previous = companion;
    companion = null;
    sourceHandoff = null;
    companionAudio = false;
    if (previous != null && signedIn) {
      try {
        await api.call(
          '/api/device-handoffs/${previous['id']}/cancel',
          method: 'POST',
        );
      } catch (_) {}
    }
    _epoch++;
    final wasGuest = isGuest;
    if (micPermission && connected) {
      try {
        await allowMicControl(false);
      } catch (_) {}
    }
    await _releaseMedia();
    if (wasGuest) {
      try {
        await api.call('/api/guest/leave', method: 'POST');
      } catch (_) {}
      guest = null;
      guestStatus = '';
      api.clear();
    }
    if (pendingMeeting.isNotEmpty && !wasGuest) {
      try {
        await api.call('/api/meetings/$pendingMeeting/gate', method: 'DELETE');
      } catch (_) {}
    }
    meeting = null;
    pendingMeeting = '';
    notice = '';
    changed();
  }

  Future<void> signOut() async {
    await leave();
    try {
      if (signedIn) await api.call('/api/logout', method: 'POST');
    } finally {
      await reset();
    }
  }

  Future<void> reset() async {
    _epoch++;
    await _releaseMedia();
    api.clear();
    companion = sourceHandoff = null;
    companionAudio = false;
    me = guest = meeting = selectedRoom = null;
    rooms = [];
    users = [];
    meetings = [];
    messages = [];
    waitingGuests = [];
    pendingMeeting = guestStatus = '';
    error = notice = '';
    changed();
  }

  @override
  void dispose() {
    _closed = true;
    _timer.cancel();
    unawaited(_releaseMedia());
    api.close();
    super.dispose();
  }
}
