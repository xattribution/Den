import 'dart:async';

import 'package:den_app/features/assistant/state/voice_chat.dart';
import 'package:den_app/features/assistant/state/ask_session.dart';
import 'package:den_app/platform/capture/capture_sources.dart';
import 'package:flutter_test/flutter_test.dart';

class _Mic implements CaptureSources {
  _Mic(this.next);
  final Future<String?> Function() next;
  int stopped = 0;
  @override
  Future<String?> listen({required void Function(String words) onWords}) async {
    final text = await next();
    if (text != null) onWords(text);
    return text;
  }

  @override
  Future<void> stopListening() async {
    stopped++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('waits for each spoken answer then listens until stop', () async {
    final script = ['Today?', 'And tomorrow?', 'Stop.'];
    final events = <String>[];
    final chat = VoiceChat(
      sources: _Mic(() async {
        events.add('listen');
        return script.removeAt(0);
      }),
      allowed: () => true,
      onProblem: fail,
      ask: (words) async => Exchange(words)
        ..answer = 'Answer $words'
        ..working = false,
      say: (words) async {
        events.add(words);
      },
    );
    addTearDown(chat.dispose);
    await chat.start();
    expect(events, ['listen', 'Answer Today?', 'listen', 'Answer And tomorrow?', 'listen']);
    expect(chat.active, isFalse);
  });
  test('late recognition after stop cannot submit', () async {
    final result = Completer<String?>();
    final mic = _Mic(() => result.future);
    final chat = VoiceChat(sources: mic, allowed: () => true, onProblem: fail, ask: (_) async => fail('submitted'));
    addTearDown(chat.dispose);
    final running = chat.start();
    chat.stop();
    result.complete('Add milk');
    await running;
    expect(mic.stopped, 1);
    expect(chat.transcript, isEmpty);
  });
  test('ask once never plays or reopens', () async {
    var turns = 0;
    final chat = VoiceChat(
      conversation: false,
      sources: _Mic(() async => 'Today?'),
      allowed: () => true,
      onProblem: fail,
      ask: (words) async {
        turns++;
        return Exchange(words)..answer = 'Swim';
      },
      say: (_) async => fail('played'),
    );
    addTearDown(chat.dispose);
    await chat.start();
    expect(turns, 1);
  });
}
