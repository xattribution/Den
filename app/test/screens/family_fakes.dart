import 'package:den_app/design/theme.dart';
import 'package:den_app/design/tokens.dart';
import 'package:den_app/platform/sync/den_network.dart';
import 'package:den_app/platform/sync/local_hub.dart';
import 'package:den_app/platform/sync/pairing.dart';
import 'package:den_net/den_net.dart' show SyncNode;
import 'package:den_app/app/app_state.dart';
import 'package:den_core/demo.dart';
import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/shots.dart';

/// Pairing that answers at once with fixed words, for screenshots of invites, approvals and joins.
class FakePairing extends PairingService {
  FakePairing({
    this.pending = const [],
    this.status,
    required this.now,
    this.found = const [],
    this.hubInfo,
    this.setup,
    this.link,
    this.invite,
    this.serving,
    this.recoveryKey,
    this.recovery,
    this.peek,
    this.admits = false,
  });

  final List<PendingJoin> pending;
  final JoinStatus? status;
  final DateTime now;
  final List<FoundHub> found;
  final HubInfo? hubInfo;
  final HubSetupSession? setup;
  final BrowserLinkSession? link;

  /// The invite [createInvite] makes; without one it says there's no hub.
  final InviteMessage? invite;

  /// The hub that served the page.
  final HubInfo? serving;

  /// What [joinWithInvite] was asked: the words and the device name it chose for "Zoe".
  final List<(String, String)> invitesUsed = [];

  /// The hub's server recovery key; without one it says there's no hub.
  final String? recoveryKey;

  /// What the words typed on "I lost my phone" find; without one, nobody.
  final RecoverySession? recovery;

  /// What [startRecovery] was asked: the words and the device name it chose for "Alex".
  final List<(String, String)> recoveriesStarted = [];

  /// What [peekInvite] finds; without one, the words find nothing.
  final InvitePeek? peek;

  /// Whether [joinWithInvite] lets the device in at once, as an invite with a key does.
  final bool admits;

  /// Whether each invite [createInvite] made was to let them in at once.
  final List<bool> invitesLetIn = [];

  /// The hubs [setUpHub] and [adoptServingHub] were asked to take in, and the device id each
  /// expected from a setup link.
  final List<(String, String?)> hubsSetUp = [];

  @override
  Future<String> hubRecoveryKey() async => recoveryKey ?? (throw const PairingException(LocalOnlyPairing.message));

  @override
  Future<RecoverySession> startRecovery(
    String text, {
    String? hubUrl,
    required String Function(String name) deviceName,
    required DeviceKind kind,
  }) async {
    recoveriesStarted.add((text, deviceName('Alex')));
    return recovery ??
        (throw const PairingException("Those words don't belong to anyone in this family. Check them against where you saved them."));
  }

  @override
  Future<HubInfo?> servingHub() async => serving;

  @override
  Future<InviteMessage> createInvite({String? memberId, bool letIn = true}) async {
    invitesLetIn.add(letIn);
    return invite ?? (throw const PairingException(LocalOnlyPairing.message));
  }

  @override
  Future<InvitePeek> peekInvite(String words, {String? hubUrl}) async =>
      peek ??
      (throw const PairingException(
        "That code isn't right, or the invite has expired. Ask for a new invite.",
        reason: PairingException.unknownCode,
      ));

  @override
  Future<JoinTicket> joinWithInvite(
    String words, {
    String? hubUrl,
    required String Function(String? forName) deviceName,
    required DeviceKind kind,
  }) async {
    invitesUsed.add((words, deviceName('Zoe')));
    return JoinTicket(familyId: 'FAMILY', familyName: 'The Carters', admitted: admits);
  }

  @override
  Future<List<FoundHub>> findHubs() async => found;

  @override
  Future<HubInfo> hubStatus(String address) async =>
      hubInfo ?? (throw const PairingException("Couldn't reach a hub at that address."));

  @override
  HubSetupSession setUpHub(HubInfo hub, String code, {String? expectDevice}) {
    hubsSetUp.add((code, expectDevice));
    return setup!;
  }

  @override
  HubSetupSession adoptServingHub(HubInfo hub, String code, {String? expectDevice}) {
    hubsSetUp.add((code, expectDevice));
    return setup ?? (throw const PairingException(LocalOnlyPairing.message));
  }

  @override
  Future<BrowserLinkSession> linkThisBrowser({required String Function() deviceName}) async =>
      link ?? (throw const PairingException(LocalOnlyPairing.message));

  @override
  Future<String> answerBrowserLink(String code) async => 'Closet hub';

  @override
  Future<JoinTicket> joinWithQr(String uri, {required String deviceName, required DeviceKind kind}) async =>
      const JoinTicket(familyId: 'FAMILY', words: ['maple', 'river', 'candle']);

  @override
  Future<JoinTicket> joinWithCode(String words, {String? hubUrl, required String deviceName, required DeviceKind kind}) async =>
      const JoinTicket(familyId: 'FAMILY', words: ['maple', 'river', 'candle']);

  @override
  Stream<JoinStatus> get joinStatus => status == null ? const Stream.empty() : Stream.value(status!);

  @override
  Future<String> createInviteQr() async =>
      'den://join?f=7Q2KX4M9PA3TBV6W&fk=Zm91bmRlcg&d=8CQ3HPLA&k=aW52aXRlcg&s=c2VjcmV0c2VjcmV0MTI4&h=http://192.168.1.20:47733&x=1792170000000';

  @override
  Future<SpokenCode> createSpokenCode() async => SpokenCode(
        words: const ['maple', 'river', 'candle', 'tiger'],
        expires: now.add(const Duration(minutes: 9, seconds: 42)).millisecondsSinceEpoch,
      );

  @override
  Stream<List<PendingJoin>> get pendingJoins => Stream.value(pending);
}

/// Pumps [screen] the way `shoot` does, without comparing, so a test can act before the shot.
/// [pushed] opens it over another page, as the app does, so its back button shows. The pairing
/// service is above the navigator, where sheets the screen opens find it too.
Future<void> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  required AppState state,
  Size size = phone,
  bool night = false,
  DenColors? theme,
  PairingService? pairing,
  bool pushed = false,
}) async {
  await loadFonts();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final scale = state.wall ? DenType.wallScale : 1.0;
  final child = Scaffold(body: SafeArea(child: screen));
  await tester.pumpWidget(
    DenScope(
      state: state,
      child: MaterialApp(
        // A fresh navigator for each screen a test pumps: its first pages are made only once.
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: denTheme(theme ?? (night ? DenColors.night : DenColors.day), typeScale: scale),
        builder: (context, navigator) => TextSizeFromState(
          child: pairing == null ? navigator! : PairingScope(service: pairing, child: navigator!),
        ),
        onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => child),
        onGenerateInitialRoutes: (_) => [
          if (pushed) MaterialPageRoute<void>(builder: (_) => const Scaffold()),
          MaterialPageRoute<void>(builder: (_) => child),
        ],
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Compares the current frame with `test/goldens/<name>.png`.
Future<void> matchShot(String name) =>
    expectLater(find.byType(MaterialApp), matchesGoldenFile('../goldens/$name.png'));

/// Pumps and compares in one step, with an optional pairing service in scope.
Future<void> shootWith(
  WidgetTester tester,
  String name,
  Widget screen, {
  required AppState state,
  Size size = phone,
  bool night = false,
  DenColors? theme,
  PairingService? pairing,
  bool pushed = false,
}) async {
  await pumpScreen(tester, screen, state: state, size: size, night: night, theme: theme, pairing: pairing, pushed: pushed);
  await matchShot(name);
}

/// The demo family's kids, oldest first by tier, and a parent.
Member kidOf(AppState state, {int index = 0}) => state.den.members.where((m) => m.isKid).elementAt(index);
Member parentOf(AppState state) => state.den.members.firstWhere((m) => m.isParent);

/// The demo family, built outside the test's fake clock: the engine's PBKDF2 for sign-ins
/// pauses on real timers, which never fire inside `testWidgets` without `runAsync`.
Future<AppState> demo(WidgetTester tester, {bool wall = false}) async => (await tester.runAsync(() => demoState(wall: wall)))!;

/// Runs engine work (writes, sign-in hashing) on the real clock.
Future<T> real<T>(WidgetTester tester, Future<T> Function() work) async => (await tester.runAsync(work)) as T;

/// A fresh engine with no family, for onboarding screens.
Future<AppState> empty(WidgetTester tester) async => (await tester.runAsync(emptyState))!;

/// A fresh engine with no family, for onboarding screens.
Future<AppState> emptyState() async {
  final den = await Den.open(storage: MemoryStorage(), keys: await DeviceKeys.generate(), now: () => demoNow.millisecondsSinceEpoch);
  return AppState(den);
}

/// The demo family as a new shared display on the kitchen wall sees it: joined, approved by
/// Alex's phone as a shared display, and synced the family space.
Future<AppState> kitchen(WidgetTester tester, {String layout = 'week', bool openCheckoff = false}) => real(tester, () async {
      final phone = await createDemoFamily(now: demoNow);
      final display = await Den.open(
        storage: MemoryStorage(),
        keys: await DeviceKeys.generate(),
        now: () => demoNow.millisecondsSinceEpoch,
      );
      await display.requestJoin(
        familyId: phone.familyId!,
        founderPubkey: phone.founderPubkey!,
        deviceName: 'Kitchen wall',
        kind: DeviceKind.display,
        mode: DeviceMode.shared,
      );
      await phone.ingest(display.changesSince(phone.versionVector));
      await phone.approveDevice(display.deviceId, mode: DeviceMode.shared);
      await phone.updateDevice(display.deviceId, {
        'display': {'layout': layout, 'openCheckoff': openCheckoff},
      });
      await display.ingest(phone.changesSince(display.versionVector, spaces: phone.spacesForDevice(display.deviceId)));
      return AppState(display, wall: true);
    });

/// The demo family as a little kid's own tablet sees it (Leo's), joined and approved for him.
Future<AppState> littleKidTablet(WidgetTester tester, {Future<void> Function(Den)? prepare}) => real(tester, () async {
      final phone = await createDemoFamily(now: demoNow);
      await prepare?.call(phone);
      final leo = phone.members.firstWhere((m) => m.tier == Tier.little);
      final tablet = await Den.open(
        storage: MemoryStorage(),
        keys: await DeviceKeys.generate(),
        now: () => demoNow.millisecondsSinceEpoch,
      );
      await tablet.requestJoin(
        familyId: phone.familyId!,
        founderPubkey: phone.founderPubkey!,
        deviceName: "Leo's tablet",
        kind: DeviceKind.tablet,
        memberId: leo.id,
      );
      await phone.ingest(tablet.changesSince(phone.versionVector));
      await phone.approveDevice(tablet.deviceId, member: leo.id, mode: DeviceMode.personal);
      await tablet.ingest(phone.changesSince(tablet.versionVector, spaces: phone.spacesForDevice(tablet.deviceId)));
      return AppState(tablet);
    });

/// A hub device named [name] approved by [phone], as the phone holds it.
Future<Den> approveHub(Den phone, {String name = 'Den hub'}) async {
  final hub = await Den.open(storage: MemoryStorage(), keys: await DeviceKeys.generate(), now: phone.now);
  await hub.requestJoin(
    familyId: phone.familyId!,
    founderPubkey: phone.founderPubkey!,
    deviceName: name,
    kind: DeviceKind.hub,
    mode: DeviceMode.hub,
  );
  await phone.ingest(hub.changesSince(const {}));
  await phone.approveDevice(hub.deviceId, mode: DeviceMode.hub);
  return hub;
}

/// The demo family after "reset the hub, keep the family", on Alex's phone: the old "Den hub",
/// approved Sep 18 and last synced with on Oct 2 at the home address, and the new "Den hub" at
/// the same address, approved today and synced with a few minutes ago.
Future<({AppState state, String oldHub, String newHub})> replacedHub(WidgetTester tester) => real(tester, () async {
      final storage = MemoryStorage();
      final keys = await DeviceKeys.generate();
      final before = await createDemoFamily(storage: storage, keys: keys, now: DateTime.utc(2026, 9, 18, 15));
      final oldHub = await approveHub(before);
      await before.close();
      final phone = await Den.open(storage: storage, keys: keys, now: () => demoNow.millisecondsSinceEpoch);
      final newHub = await approveHub(phone);
      final address = Uri.parse('ws://192.168.1.20:47733/ws');
      final network = DenNetwork(
        phone,
        localHub: FakeLocalHub(),
        hubs: [address],
        seen: {
          oldHub.deviceId: HubSighting(DateTime.utc(2026, 10, 2, 23, 40).millisecondsSinceEpoch, address),
          newHub.deviceId: HubSighting(demoNow.subtract(const Duration(minutes: 4)).millisecondsSinceEpoch, address),
        },
      );
      return (state: AppState(phone, network: network), oldHub: oldHub.deviceId, newHub: newHub.deviceId);
    });

/// A fixed hub, for screenshots of adding one.
final HubInfo closetHub = HubInfo(
  base: Uri.parse('http://192.168.1.20:47733'),
  paired: false,
  device: 'H7Q2KX4M9PA3TBV6',
  name: 'Closet hub',
  stage: 'waiting_for_code',
);

/// A hub setup frozen at one stage.
class FakeHubSetup extends HubSetupSession {
  FakeHubSetup(this.stage, {this.error, this.hubWords = const ['lantern', 'meadow', 'copper']});
  @override
  final HubSetupStage stage;
  @override
  final String? error;
  @override
  final List<String> hubWords;
  @override
  HubInfo get hub => closetHub;
  @override
  List<String> get words => const ['lantern', 'meadow', 'copper'];
  @override
  Future<void> approve() async {}
  @override
  Future<void> cancel() async {}
}

/// A browser link code waiting for a phone.
class FakeBrowserLink extends BrowserLinkSession {
  FakeBrowserLink({required this.expires, this.stage = LinkStage.waiting});
  @override
  final int expires;
  @override
  final LinkStage stage;
  @override
  String get uri => 'den://link?hub=H7Q2KX4M9PA3TBV6&slot=c2xvdHNsb3RzbG90c2xvdA&u=http%3A%2F%2F192.168.1.20%3A47733';
  @override
  Uri get hub => Uri.parse('http://192.168.1.20:47733');
  @override
  String? get error => null;
  @override
  JoinTicket? get ticket => null;
  @override
  Future<void> cancel() async {}
}

/// An in-process hub frozen in one state, for Settings screenshots.
class FakeLocalHub extends LocalHub {
  FakeLocalHub({this.state = LocalHubState.off, this.connected = 0, this.error});
  @override
  final LocalHubState state;
  @override
  final int connected;
  @override
  final String? error;
  @override
  List<Uri> get addresses => state == LocalHubState.running ? [Uri.parse('http://192.168.1.20:47733')] : const [];
  @override
  SyncNode? get node => null;
  @override
  Future<void> start(Den den, {Uri? relay}) async {}
  @override
  Future<void> stop() async {}
}

/// The demo family with this device's network; with [hub], Alex's phone is the family's hub.
Future<AppState> networked(WidgetTester tester, {LocalHub? localHub, bool hub = false, List<Uri> hubs = const []}) =>
    real(tester, () async {
      final state = await demoState();
      if (hub) await state.den.setThisDeviceMode(DeviceMode.hub);
      final network = DenNetwork(state.den, localHub: localHub ?? FakeLocalHub(), hubs: hubs);
      return AppState(state.den, network: network);
    });
