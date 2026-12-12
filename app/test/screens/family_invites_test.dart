import 'dart:async';

import 'package:den_app/features/family/widgets/invite_sheet.dart';
import 'package:den_app/platform/sync/pairing.dart';
import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/shots.dart';
import 'family_fakes.dart';

InviteMessage _invite(String who, {String? key}) => InviteMessage(
      words: [who, 'river', 'candle', 'tiger'],
      link: Uri.parse('https://den.example.com/#/join/$who-river-candle-tiger'),
      expires: demoNow.add(const Duration(hours: 12)).millisecondsSinceEpoch,
      familyName: 'The Carters',
      forName: who,
      letsIn: key != null,
      inviteKey: key,
    );

class _SlowHub extends FakePairing {
  _SlowHub() : super(now: demoNow);

  final requests = <String, Completer<InviteMessage>>{};

  @override
  Future<InviteMessage> createInvite({String? memberId, bool letIn = true}) {
    invitesLetIn.add(letIn);
    final result = Completer<InviteMessage>();
    requests[memberId!] = result;
    return result.future;
  }
}

void main() {
  testWidgets('a late link cannot replace the new recipient’s invitation', (tester) async {
    final state = await demo(tester);
    final pairing = _SlowHub();
    String id(String name) => state.den.members.firstWhere((m) => m.name == name).id;
    await pumpScreen(tester, InviteSheet(now: () => demoNow), state: state, pairing: pairing);
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Priya'));
    await tester.pumpAndSettle();
    expect(pairing.invitesLetIn, [true, false], reason: 'parents start with approval');
    pairing.requests[id('Priya')]!.complete(_invite('Priya'));
    await tester.pumpAndSettle();
    pairing.requests[id('Maya')]!.complete(_invite('Maya'));
    await tester.pumpAndSettle();
    expect(find.text('Priya river candle tiger'), findsOneWidget);
    expect(find.text('Maya river candle tiger'), findsNothing);
  });

  testWidgets('inviting a second person leaves the first copied key active', (tester) async {
    final state = await demo(tester);
    final maya = state.den.members.firstWhere((m) => m.name == 'Maya');
    final key = await real(tester, () async => state.den.createInviteKey(
          member: maya.id,
          publicKey: (await InviteKey.generate()).publicKey,
          expires: demoNow.add(const Duration(hours: 12)).millisecondsSinceEpoch,
        ));
    final pairing = _SlowHub();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await pumpScreen(tester, InviteSheet(now: () => demoNow), state: state, pairing: pairing, size: const Size(390, 1700));
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    pairing.requests[maya.id]!.complete(_invite('Maya', key: key));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(findWords('Copied. Paste it into a message to Maya.'), findsOneWidget);
    await tester.tap(find.text('Priya'));
    await tester.pumpAndSettle();
    expect(state.den.inviteKey(key)?.key, isNotNull);
  });

  testWidgets('an ended sitter cannot receive a new invite from either entry point', (tester) async {
    final state = await demo(tester);
    final sam = await real(tester, () async {
      final id = await state.den.addMember(name: 'Sam', role: Role.guest);
      await state.den.updateMember(id, {'until': '2026-10-15'});
      return id;
    });
    final pairing = FakePairing(now: demoNow);
    await pumpScreen(tester, const InviteSheet(), state: state, pairing: pairing);
    expect(find.text('Sam'), findsNothing);
    await pumpScreen(tester, InviteSheet(memberId: sam), state: state, pairing: pairing);
    expect(pairing.invitesLetIn, isEmpty);
    expect(find.text('Send invite'), findsNothing);
  });

  testWidgets('add a new sitter from Invite and set a last day before sharing', (tester) async {
    final state = await demo(tester);
    final pairing = FakePairing(now: demoNow, invite: _invite('Sam'));
    await pumpScreen(tester, InviteSheet(now: () => demoNow), state: state, pairing: pairing);
    await tester.tap(find.text('Add someone'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Sam');
    await tester.tap(find.text('Sitter'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Add Sam'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
    expect(pairing.invitesLetIn, [false]);
    expect(findWords('Invite Sam'), findsOneWidget);
    await tester.tap(find.text('Sitter access · No end'));
    await tester.pumpAndSettle();
    expect(findWords("Sam's last day"), findsOneWidget);
  });

  testWidgets('a kid cannot request a link even if the sheet is opened directly', (tester) async {
    final state = await littleKidTablet(tester);
    final pairing = FakePairing(now: demoNow);
    await pumpScreen(tester, InviteSheet(memberId: state.me!.id), state: state, pairing: pairing);
    expect(pairing.invitesLetIn, isEmpty);
    expect(find.text('Send invite'), findsNothing);
  });
}
