import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/theme/app_theme.dart';
import '../../data/languages.dart';
import '../../models/models.dart';
import '../../services/ai_service.dart';
import '../../services/backend/backend.dart';
import '../../services/session.dart';
import '../../services/settings_controller.dart';
import '../../services/speech_service.dart';
import '../../services/translation_service.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';

/// Optional TURN server (needed on many mobile networks):
/// --dart-define=TURN_URL=turn:host:3478 --dart-define=TURN_USER=u --dart-define=TURN_PASS=p
const _turnUrl = String.fromEnvironment('TURN_URL');
const _turnUser = String.fromEnvironment('TURN_USER');
const _turnPass = String.fromEnvironment('TURN_PASS');

/// Audio / video call over WebRTC with live translated captions.
///
/// Each phone turns its own speech into text, shares the text with the other
/// side, and each side reads it translated into their own language. No
/// synthetic voice is used: you hear the real person and read the translation.
class CallScreen extends StatefulWidget {
  const CallScreen.outgoing({super.key, required String this.peerUid, required this.video, this.chatId})
      : incomingCall = null;
  CallScreen.incoming({super.key, required CallSession call})
      : incomingCall = call,
        peerUid = call.callerId,
        video = call.video,
        chatId = call.chatId;

  final CallSession? incomingCall;
  final String? peerUid;
  final bool video;
  final String? chatId;

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with TickerProviderStateMixin {
  late final ZeeBackend _backend;
  late final SpeechService _speech;
  late final TranslationService _translator;
  late final Session _session;
  late final SettingsController _settings;
  late final AiService _ai;
  final _uuid = const Uuid();

  final _localRenderer = RTCVideoRenderer();
  final _remoteRenderer = RTCVideoRenderer();
  RTCPeerConnection? _pc;
  MediaStream? _local;
  bool _remoteVideo = false;
  bool _remoteSet = false;
  final _pendingIce = <RTCIceCandidate>[];

  String? _callId;
  CallSession? _call;
  final _subs = <StreamSubscription>[];
  final _captions = <Caption>[];
  final _translations = <String, String>{};

  bool _muted = false;
  bool _cameraOff = false;
  bool _speaker = true;
  late bool _captionsOn;
  bool _listening = false;
  bool _ended = false;
  bool _accepting = false;
  Timer? _ticker, _timeout;
  Offset _pip = const Offset(16, 120);
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  bool get _isCaller => widget.incomingCall == null;
  String get _peer => widget.peerUid!;
  bool get _connected => _call?.state == CallState.accepted;
  String get _myLang => _session.me?.lang ?? 'en';

  @override
  void initState() {
    super.initState();
    // Resolve providers now so dispose() never needs the context.
    _backend = context.read<ZeeBackend>();
    _speech = context.read<SpeechService>();
    _translator = context.read<TranslationService>();
    _session = context.read<Session>();
    _settings = context.read<SettingsController>();
    _ai = context.read<AiService>();
    _captionsOn = widget.chatId == null ? _settings.callCaptions : _settings.captionsFor(widget.chatId!);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _connected) setState(() {});
    });
    _init();
  }

  Future<void> _init() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();
    if (_isCaller) {
      await _openMedia();
      _callId = await _backend.createCall(peerUid: _peer, video: widget.video, chatId: widget.chatId);
      await _setupPeer(caller: true);
      _watch();
      _timeout = Timer(const Duration(seconds: 45), () {
        if (_call?.state == CallState.ringing) _hangUp(missed: true);
      });
    } else {
      _callId = widget.incomingCall!.id;
      _call = widget.incomingCall;
      _watch();
    }
    if (mounted) setState(() {});
  }

  Future<void> _openMedia() async {
    try {
      _local = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': widget.video ? {'facingMode': 'user'} : false,
      });
      _localRenderer.srcObject = _local;
      if (!kIsWeb) await Helper.setSpeakerphoneOn(widget.video);
      _speaker = widget.video;
    } catch (e) {
      debugPrint('getUserMedia failed: $e');
    }
  }

  Future<void> _setupPeer({required bool caller}) async {
    if (_backend.isDemo) return; // Demo friends are simulated; no real peer.
    _pc = await createPeerConnection({
      'iceServers': [
        {'urls': 'stun:stun.l.google.com:19302'},
        {'urls': 'stun:stun1.l.google.com:19302'},
        if (_turnUrl.isNotEmpty) {'urls': _turnUrl, 'username': _turnUser, 'credential': _turnPass},
      ],
      'sdpSemantics': 'unified-plan',
    });
    for (final t in _local?.getTracks() ?? <MediaStreamTrack>[]) {
      await _pc!.addTrack(t, _local!);
    }
    _pc!.onTrack = (e) {
      if (e.streams.isNotEmpty) {
        _remoteRenderer.srcObject = e.streams.first;
        if (mounted) setState(() => _remoteVideo = e.streams.first.getVideoTracks().isNotEmpty);
      }
    };
    _pc!.onIceCandidate = (c) {
      if (c.candidate != null && _callId != null) _backend.addIceCandidate(_callId!, caller, c.toMap());
    };
    _subs.add(_backend.watchIceCandidates(_callId!, !caller).listen((list) {
      for (final m in list) {
        final c = RTCIceCandidate(m['candidate'], m['sdpMid'], m['sdpMLineIndex']);
        // Candidates can arrive before the other side's description.
        _remoteSet ? _pc?.addCandidate(c) : _pendingIce.add(c);
      }
    }));
    if (caller) {
      final offer = await _pc!.createOffer();
      await _pc!.setLocalDescription(offer);
      await _backend.updateCall(_callId!, {'offer': offer.toMap()});
    }
  }

  Future<void> _setRemote(Map<String, dynamic> d) async {
    if (_remoteSet || _pc == null) return;
    await _pc!.setRemoteDescription(RTCSessionDescription(d['sdp'], d['type']));
    _remoteSet = true;
    for (final c in _pendingIce) {
      await _pc?.addCandidate(c);
    }
    _pendingIce.clear();
  }

  void _watch() {
    _subs.add(_backend.watchCall(_callId!).listen((c) async {
      if (c == null || !mounted) return;
      final was = _call?.state;
      _call = c;
      if (_isCaller && c.answer != null) await _setRemote(c.answer!);
      if (!mounted) return;
      if (c.state == CallState.accepted && was != CallState.accepted) {
        _timeout?.cancel();
        HapticFeedback.mediumImpact();
        if (_captionsOn) _startListening();
      }
      if ((c.state == CallState.ended || c.state == CallState.declined || c.state == CallState.missed) && !_ended) {
        _finish();
      }
      setState(() {});
    }));
    _subs.add(_backend.watchCaptions(_callId!).listen((list) {
      for (final cap in list) {
        if (_captions.any((x) => x.id == cap.id)) continue;
        _captions.add(cap);
        if (cap.speakerId != _session.uid) _translateCaption(cap);
      }
      if (mounted) setState(() {});
    }));
  }

  Future<void> _translateCaption(Caption c) async {
    if (!_captionsOn) return;
    final target = _myLang;
    if (Languages.normalize(c.lang) == target) return;
    // The speaker's phone usually translated it for me already.
    if (c.translation != null && c.translationLang == target) {
      if (mounted) setState(() => _translations[c.id] = c.translation!);
      return;
    }
    final out = await _translator.translate(c.text, c.lang, target);
    if (out != null && mounted) setState(() => _translations[c.id] = out);
  }

  Future<void> _accept() async {
    if (_accepting) return;
    setState(() => _accepting = true);
    await _openMedia();
    if (!_backend.isDemo) {
      await _setupPeer(caller: false);
      // The caller may still be preparing its offer.
      for (var i = 0; i < 50 && _call?.offer == null && !_ended; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
      final offer = _call?.offer;
      if (offer == null || _ended || _pc == null) {
        await _hangUp();
        return;
      }
      {
        await _setRemote(offer);
        final answer = await _pc!.createAnswer();
        await _pc!.setLocalDescription(answer);
        await _backend.updateCall(_callId!, {'answer': answer.toMap()});
      }
    }
    await _backend.updateCall(_callId!, {'state': CallState.accepted.name, 'startedAt': true});
  }

  // ── Live captions: my speech → text → shared ─────────────────────────────

  Future<void> _startListening() async {
    if (_listening || _ended || !_captionsOn || _muted) return;
    // Live calls: capture my voice from the call itself (no fight over the mic)
    // and let Gemini write and translate it piece by piece.
    if (!_backend.isDemo && _pc != null && _ai.available) {
      unawaited(_captionLoop());
      return;
    }
    _listening = true;
    final ok = await _speech.start(
      language: Languages.byCode(_myLang),
      pauseFor: const Duration(seconds: 2),
      onResult: (text, isFinal) {
        if (!mounted) return;
        if (isFinal && text.trim().isNotEmpty && _callId != null) {
          _backend.addCaption(
            _callId!,
            Caption(id: _uuid.v4(), speakerId: _session.uid, text: text.trim(), lang: _myLang, at: DateTime.now()),
          );
        }
      },
      onDone: () {
        _listening = false;
        // Keep listening for the whole call.
        if (mounted && !_ended && _captionsOn && !_muted) {
          Future.delayed(const Duration(milliseconds: 250), _startListening);
        }
      },
    );
    if (!ok) _listening = false;
  }

  static const _piece = Duration(seconds: 7);

  /// What my captions are doing right now (shown under "Live translation").
  String? _capStatus;
  void _status(String? s) {
    if (mounted) setState(() => _capStatus = s);
  }

  Future<void> _captionLoop() async {
    if (_listening) return;
    _listening = true;
    final dir = await getTemporaryDirectory();
    final peerLang = _session.user(_peer)?.lang ?? _myLang;
    var n = 0;
    _status('Listening to you…');
    try {
      while (_listening && !_ended && _captionsOn && !_muted && mounted) {
        final path = '${dir.path}/caption_${_callId}_${n++ % 6}.m4a';
        final rec = MediaRecorder();
        try {
          await rec.start(path, audioChannel: RecorderAudioChannel.INPUT);
        } catch (e) {
          debugPrint('Call recording unavailable: $e');
          _status('Captions: can’t record call audio on this phone');
          break;
        }
        await Future<void>.delayed(_piece);
        try {
          await rec.stop();
        } catch (_) {
          break; // call ended while recording
        }
        if (_ended) break;
        unawaited(_captionPiece(File(path), peerLang));
      }
    } finally {
      _listening = false;
    }
  }

  int _inFlight = 0;

  Future<void> _captionPiece(File file, String peerLang) async {
    try {
      await Future<void>.delayed(const Duration(milliseconds: 300)); // let the file finish
      if (!await file.exists() || await file.length() < 1000) {
        debugPrint('Caption piece empty: ${await file.exists() ? await file.length() : -1} bytes');
        _status('Captions: no call audio recorded yet');
        return;
      }
      final wavPath = await AiService.toWav(file.path);
      if (wavPath == null) {
        _status('Captions: couldn’t read the call audio');
        return;
      }
      final wav = await File(wavPath).readAsBytes();
      final level = AiService.loudness(wav);
      debugPrint('Caption piece: ${wav.length} bytes, loudness ${level.round()}');
      if (level < 120) {
        _status('Listening to you…');
        return; // silence: don't spend free AI quota
      }
      _inFlight++;
      _status('Translating what you said…');
      final c = await _ai.callCaption(wav, speakerLang: _myLang, to: peerLang);
      _inFlight--;
      if (c == null) {
        final err = _ai.lastCaptionError;
        _ai.lastCaptionError = null;
        _status(err == null
            ? 'Listening to you…'
            : err.contains('quota') || err.contains('429') || err.contains('exhausted')
                ? 'Captions paused: free AI limit reached for now'
                : 'Captions: AI request failed');
        return;
      }
      if (_callId == null) return;
      await _backend.addCaption(
        _callId!,
        Caption(
          id: _uuid.v4(),
          speakerId: _session.uid,
          text: c.text,
          lang: c.lang,
          at: DateTime.now(),
          translation: c.translation,
          translationLang: c.translation == null ? null : peerLang,
        ),
      );
      if (_inFlight == 0) _status('Listening to you…');
    } catch (e) {
      debugPrint('Caption piece failed: $e');
      _status('Captions: couldn’t send the caption');
    }
  }

  Future<void> _stopListening() async {
    _listening = false;
    await _speech.cancel();
  }

  // ── Controls ────────────────────────────────────────────────────────────

  void _toggleMute() {
    setState(() => _muted = !_muted);
    for (final t in _local?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !_muted;
    }
    _muted ? _stopListening() : _startListening();
  }

  void _toggleCamera() {
    setState(() => _cameraOff = !_cameraOff);
    for (final t in _local?.getVideoTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !_cameraOff;
    }
  }

  Future<void> _switchCamera() async {
    final t = _local?.getVideoTracks().firstOrNull;
    if (t != null) await Helper.switchCamera(t);
  }

  Future<void> _toggleSpeaker() async {
    setState(() => _speaker = !_speaker);
    if (!kIsWeb) await Helper.setSpeakerphoneOn(_speaker);
  }

  void _toggleCaptions() {
    setState(() => _captionsOn = !_captionsOn);
    if (_captionsOn) {
      _startListening();
      for (final c in _captions.where((c) => c.speakerId != _session.uid)) {
        if (!_translations.containsKey(c.id)) _translateCaption(c);
      }
    } else {
      _stopListening();
    }
  }

  Future<void> _hangUp({bool missed = false}) async {
    if (_ended) return;
    final id = _callId;
    if (id != null) {
      final state = _call?.state == CallState.ringing
          ? (_isCaller ? (missed ? CallState.missed : CallState.ended) : CallState.declined)
          : CallState.ended;
      await _backend.updateCall(id, {'state': state.name, 'endedAt': true});
    }
    _finish();
  }

  void _finish() {
    if (_ended) return;
    _ended = true;
    HapticFeedback.heavyImpact();
    _postSummary();
    _cleanup();
    Future.delayed(const Duration(milliseconds: 900), () {
      if (mounted) Navigator.of(context).maybePop();
    });
    if (mounted) setState(() {});
  }

  void _postSummary() {
    // Only the caller writes the call bubble, so it appears once in the chat.
    final chatId = widget.chatId;
    if (!_isCaller || chatId == null) return;
    final c = _call;
    final missed = c == null || c.startedAt == null;
    _backend.sendMessage(Message(
      id: _uuid.v4(),
      chatId: chatId,
      senderId: _session.uid,
      type: MsgType.call,
      text: missed ? 'No answer' : formatDuration(c.duration),
      callVideo: widget.video,
      callMissed: missed,
      createdAt: DateTime.now(),
    ));
  }

  void _cleanup() {
    _ticker?.cancel();
    _timeout?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _speech.cancel();
    _local?.getTracks().forEach((t) => t.stop());
    _local?.dispose();
    _local = null;
    _pc?.close();
    _pc = null;
  }

  @override
  void dispose() {
    if (!_ended) {
      final id = _callId;
      if (id != null) _backend.updateCall(id, {'state': CallState.ended.name, 'endedAt': true});
      _cleanup();
    }
    _pulse.dispose();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    super.dispose();
  }

  // ── UI ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final peer = session.user(_peer);
    final speech = context.watch<SpeechService>();
    final ringingIn = !_isCaller && _call?.state == CallState.ringing && !_accepting;
    final status = _ended
        ? 'Call ended'
        : _connected
            ? formatDuration(_call!.duration)
            : _isCaller
                ? (_call?.state == CallState.ringing ? 'Ringing…' : 'Calling…')
                : 'Incoming ${widget.video ? 'video' : 'voice'} call';

    return PopScope(
      canPop: _ended,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _hangUp();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Container(
          decoration: const BoxDecoration(gradient: AppColors.callGradient),
          child: Stack(children: [
            // Remote video fills the screen when available.
            if (widget.video && _remoteVideo)
              Positioned.fill(
                child: RTCVideoView(_remoteRenderer, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
              )
            else
              Positioned.fill(
                child: Column(children: [
                  const Spacer(flex: 2),
                  AnimatedBuilder(
                    animation: _pulse,
                    builder: (_, c) => CustomPaint(
                      painter: _RingsPainter(_connected ? 0 : _pulse.value, speech.soundLevel),
                      child: c,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(36),
                      child: UserAvatar(user: peer, uid: _peer, size: 130),
                    ),
                  ),
                  const Spacer(flex: 5),
                ]),
              ),
            SafeArea(
              child: Column(children: [
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  const Icon(Icons.lock_rounded, color: Colors.white54, size: 13),
                  const SizedBox(width: 6),
                  Text(_backend.isDemo ? 'Demo call · simulated friend' : 'Zeechat call',
                      style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ]),
                const SizedBox(height: 10),
                Text(peer?.name ?? '…',
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(status, key: ValueKey(status.length > 6 ? status : 'time'),
                      style: const TextStyle(color: Colors.white70, fontSize: 15)),
                ),
                if (peer != null && _connected)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '${Languages.byCode(peer.lang).flag} ${Languages.byCode(peer.lang).name}  ⇄  ${Languages.byCode(_myLang).flag} ${Languages.byCode(_myLang).name}',
                      style: const TextStyle(color: Colors.white60, fontSize: 12.5),
                    ),
                  ),
                const Spacer(),
                if (_connected && _captionsOn) _captionPanel(session),
                const SizedBox(height: 12),
                ringingIn ? _incomingControls() : _controls(),
                const SizedBox(height: 24),
              ]),
            ),
            if (widget.video && _local != null && !_cameraOff)
              Positioned(
                left: _pip.dx,
                top: _pip.dy,
                child: GestureDetector(
                  onPanUpdate: (d) {
                    final s = MediaQuery.sizeOf(context);
                    setState(() => _pip = Offset(
                          (_pip.dx + d.delta.dx).clamp(8, s.width - 128),
                          (_pip.dy + d.delta.dy).clamp(40, s.height - 230),
                        ));
                  },
                  onDoubleTap: _switchCamera,
                  child: Container(
                    width: 112,
                    height: 160,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: Colors.white24, width: 2),
                      boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 16)],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: RTCVideoView(_localRenderer,
                        mirror: true, objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _captionPanel(Session session) {
    // Only the other person's words, in my language. My own words go to their screen.
    final theirs = _captions.where((c) => c.speakerId != session.uid).toList();
    final recent = theirs.length > 3 ? theirs.sublist(theirs.length - 3) : theirs;
    final peerName = session.nameOf(_peer).split(' ').first;
    // Only problems with my own captions are worth showing here.
    final problem = _capStatus != null && _capStatus!.startsWith('Captions') ? _capStatus : null;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      constraints: const BoxConstraints(maxHeight: 260),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        const Row(children: [
          Icon(Icons.closed_caption_rounded, color: Colors.white54, size: 16),
          SizedBox(width: 6),
          Text('Live translation', style: TextStyle(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 6),
        if (problem != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(problem, style: const TextStyle(color: Colors.white54, fontSize: 12, fontStyle: FontStyle.italic)),
          ),
        if (recent.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text('What $peerName says will appear here in ${Languages.byCode(_myLang).name}.',
                style: const TextStyle(color: Colors.white54, fontSize: 13)),
          ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            reverse: true,
            children: [
              for (final c in recent.reversed) _captionLine(c, session),
            ].reversed.toList(),
          ),
        ),
      ]),
    );
  }

  Widget _captionLine(Caption c, Session session) {
    final mine = c.speakerId == session.uid;
    final tr = _translations[c.id];
    final lang = Languages.byCode(mine ? c.lang : (tr == null ? c.lang : _myLang));
    final waiting = !mine && tr == null && Languages.normalize(c.lang) != _myLang;
    return TweenAnimationBuilder<double>(
      key: ValueKey(c.id),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 350),
      builder: (_, v, child) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 10 * (1 - v)), child: child)),
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(mine ? 'You' : session.nameOf(c.speakerId).split(' ').first,
              style: TextStyle(color: mine ? Colors.white38 : AppColors.primary, fontSize: 11.5, fontWeight: FontWeight.w700)),
          Text(
            mine ? c.text : (tr ?? (waiting ? 'Translating…' : c.text)),
            textDirection: lang.rtl ? TextDirection.rtl : TextDirection.ltr,
            style: TextStyle(
              color: mine ? Colors.white60 : Colors.white,
              fontSize: mine ? 14 : 18,
              fontWeight: mine ? FontWeight.w500 : FontWeight.w700,
              height: 1.3,
            ),
          ),
        ]),
      ),
    );
  }

  Widget _controls() {
    return Glass(
      radius: 36,
      color: Colors.white.withValues(alpha: 0.08),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _CallButton(icon: _muted ? Icons.mic_off_rounded : Icons.mic_rounded, active: _muted, onTap: _toggleMute),
        if (widget.video) ...[
          _CallButton(icon: _cameraOff ? Icons.videocam_off_rounded : Icons.videocam_rounded, active: _cameraOff, onTap: _toggleCamera),
          _CallButton(icon: Icons.cameraswitch_rounded, onTap: _switchCamera),
        ] else
          _CallButton(icon: _speaker ? Icons.volume_up_rounded : Icons.hearing_rounded, active: _speaker, onTap: _toggleSpeaker),
        _CallButton(icon: Icons.closed_caption_rounded, active: _captionsOn, onTap: _toggleCaptions),
        _CallButton(icon: Icons.call_end_rounded, color: AppColors.danger, onTap: _hangUp),
      ]),
    );
  }

  Widget _incomingControls() {
    return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
      Column(children: [
        _CallButton(icon: Icons.call_end_rounded, color: AppColors.danger, size: 70, onTap: _hangUp),
        const SizedBox(height: 8),
        const Text('Decline', style: TextStyle(color: Colors.white70)),
      ]),
      Column(children: [
        ScaleTransition(
          scale: Tween(begin: 1.0, end: 1.12).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
          child: _CallButton(
            icon: widget.video ? Icons.videocam_rounded : Icons.call_rounded,
            color: AppColors.success,
            size: 70,
            onTap: _accept,
          ),
        ),
        const SizedBox(height: 8),
        const Text('Accept', style: TextStyle(color: Colors.white70)),
      ]),
    ]);
  }
}

class _CallButton extends StatelessWidget {
  const _CallButton({required this.icon, required this.onTap, this.active = false, this.color, this.size = 56});
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color ?? (active ? Colors.white : Colors.white.withValues(alpha: 0.14)),
          ),
          child: Icon(icon, color: color != null ? Colors.white : (active ? Colors.black : Colors.white), size: size * 0.45),
        ),
      ),
    );
  }
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.t, this.level);
  final double t;
  final double level;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final base = size.width / 2 - 30;
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1.0;
      final r = base + p * 60 + level * 14;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppColors.primary.withValues(alpha: (1 - p) * (t == 0 ? 0.25 + level * 0.4 : 0.5)),
      );
    }
    if (t == 0) {
      canvas.drawCircle(c, base + 6 + level * 10 + sin(level) * 2,
          Paint()..color = AppColors.primary.withValues(alpha: 0.12 + level * 0.2));
    }
  }

  @override
  bool shouldRepaint(covariant _RingsPainter old) => old.t != t || old.level != level;
}
