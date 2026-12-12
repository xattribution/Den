import 'dart:async';

import 'package:den_capture/den_capture.dart' show ReaderException;
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../../platform/capture/capture_sources.dart';
import 'ask_session.dart';

enum VoicePhase { idle, listening, thinking, speaking }

/// One foreground conversation. No recognition while the speaker is playing,
/// and a late callback from a stopped turn cannot submit another question.
class VoiceChat extends ChangeNotifier {
  VoiceChat({
    this.conversation = true,
    required this.sources,
    required this.ask,
    required this.allowed,
    required this.onProblem,
    Future<void> Function(String)? say,
    Future<void> Function()? silence,
  }) : _say = say,
       _silence = silence;
  final bool conversation;
  final CaptureSources sources;
  final Future<Exchange?> Function(String) ask;
  final bool Function() allowed;
  final ValueChanged<String> onProblem;
  final Future<void> Function(String)? _say;
  final Future<void> Function()? _silence;
  FlutterTts? _tts;
  VoicePhase phase = VoicePhase.idle;
  String transcript = '';
  int _generation = 0;
  bool _disposed = false;
  bool get active => phase != VoicePhase.idle;

  void _change(VoicePhase value) {
    phase = value;
    if (!_disposed) notifyListeners();
  }

  Future<void> _play(String words, int token) async {
    if (_say != null) return _say(words);
    final tts = _tts ??= FlutterTts();
    await tts.awaitSpeakCompletion(true);
    if (token != _generation || !allowed()) return;
    if (await tts.speak(words) != 1) throw StateError('Audio unavailable');
  }

  Future<void> start() async {
    if (active || _disposed || !allowed()) return;
    final token = ++_generation;
    bool live() => !_disposed && token == _generation && allowed();
    try {
      while (live()) {
        transcript = '';
        _change(VoicePhase.listening);
        final heard = await sources
            .listen(
              onWords: (words) {
                if (!live() || phase != VoicePhase.listening) return;
                transcript = words;
                notifyListeners();
              },
            )
            .timeout(const Duration(seconds: 45));
        if (!live() || heard == null || heard.trim().isEmpty) break;
        final words = heard.trim();
        if (RegExp(r'^(stop|stop listening|end conversation|goodbye)[.!?]*$', caseSensitive: false).hasMatch(words)) break;
        transcript = words;
        _change(VoicePhase.thinking);
        final response = await ask(words);
        if (!conversation || !live() || response == null) break;
        final pending = response.pending;
        final reply =
            response.problem?.message ??
            (pending != null
                ? '${pending.preview} Please review this on screen.'
                : response.answer.isNotEmpty
                ? response.answer
                : response.changes.map((c) => c.words).join('. '));
        if (reply.trim().isEmpty) break;
        _change(VoicePhase.speaking);
        await _play(reply, token).timeout(const Duration(seconds: 90));
        if (!live() || pending != null || response.problem != null) break;
        await Future<void>.delayed(const Duration(milliseconds: 300));
      }
    } on ReaderException catch (e) {
      if (live()) onProblem(e.message);
    } on Object {
      if (live()) onProblem('Voice stopped. You can continue by typing.');
    } finally {
      if (token == _generation) stop();
    }
  }

  void stop() {
    ++_generation;
    final previous = phase;
    transcript = '';
    if (previous == VoicePhase.idle) return;
    _change(VoicePhase.idle);
    unawaited(_quiet(previous));
  }

  Future<void> _quiet(VoicePhase previous) async {
    try {
      if (previous == VoicePhase.listening) await sources.stopListening();
      if (previous == VoicePhase.speaking) {
        if (_silence != null) {
          await _silence();
        } else {
          await _tts?.stop();
        }
      }
    } on Object {
      // The platform may already have ended the session on interruption.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    stop();
    super.dispose();
  }
}
