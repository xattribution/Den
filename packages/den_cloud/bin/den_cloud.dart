import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:den_cloud/enrollment.dart';
import 'package:den_cloud/portal.dart';
import 'package:den_cloud/services.dart';
import 'package:den_cloud/store.dart';
import 'package:den_hub/den_hub.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf;
import 'package:sqlite3/sqlite3.dart';

Future<void> main() async {
  final env = Platform.environment;
  String need(String name) {
    final value = env[name];
    if (value == null || value.isEmpty) throw StateError('Missing $name');
    return value;
  }

  final policy = Enrollment.fromEnvironment(env);
  final origin = need('DEN_CLOUD_ORIGIN');
  final uri = Uri.parse(origin);
  final token = need('DEN_CLOUD_TOKEN');
  if (!uri.isScheme('https') || uri.origin != origin || token.length < 32) {
    throw StateError('Use an HTTPS origin and a strong service credential');
  }
  final providers = SignInProviders(
    google: env.containsKey('GOOGLE_CLIENT_ID')
        ? OidcProvider.google(clientId: need('GOOGLE_CLIENT_ID'), clientSecret: need('GOOGLE_CLIENT_SECRET'))
        : null,
    apple: env.containsKey('APPLE_SERVICES_ID')
        ? OidcProvider.apple(
            servicesId: need('APPLE_SERVICES_ID'),
            key: AppleKey(
              keyId: need('APPLE_KEY_ID'),
              teamId: need('APPLE_TEAM_ID'),
              privateKey: readP8(File(need('APPLE_KEY_FILE')).readAsStringSync()),
            ),
          )
        : null,
  );
  if (providers.all.isEmpty) throw StateError('Configure Google or Apple');
  final db = Store(sqlite3.open(need('DEN_CLOUD_DB')), () => DateTime.now().millisecondsSinceEpoch);
  db.prune();
  Timer.periodic(const Duration(minutes: 15), (_) {
    try {
      db.prune();
    } on Object {
      stderr.writeln('Account cleanup deferred');
    }
  });
  final standby = <String>{};
  final nodes = <String, Node>{};
  for (final n in jsonDecode(File(need('DEN_CLOUD_NODES')).readAsStringSync()) as List) {
    final name = n['domain'] as String;
    final capacity = n['capacity'] as int;
    if (!RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(name) || capacity <= 0 || nodes.containsKey(name)) {
      throw StateError('Invalid node');
    }
    if (n['standby'] == true) standby.add(name);
    nodes[name] = Node(n['port'], n['data']);
    db.run('INSERT INTO nodes(name,capacity) VALUES(?,?) ON CONFLICT(name) DO UPDATE SET capacity=excluded.capacity', [
      name,
      capacity,
    ]);
  }
  final client = http.Client();
  final billing = env.containsKey('STRIPE_SECRET')
      ? Billing(db, client, need('STRIPE_SECRET'), need('STRIPE_PRICE'), origin)
      : null;
  final fleet = Fleet(nodes, client);
  final expansion = standby.isEmpty
      ? null
      : Expansion(db, fleet, Uri.parse(need('DEN_DEPLOY_URL')), need('DEN_DEPLOY_TOKEN'), standby);
  if (expansion != null) {
    var busy = false;
    Future<void> reconcile() async {
      if (busy) return;
      busy = true;
      try {
        await expansion.reconcile(automatic: env['DEN_AUTOSCALE'] == '1');
      } on Object {
        stderr.writeln('Capacity check deferred');
      } finally {
        busy = false;
      }
    }

    unawaited(reconcile());
    Timer.periodic(const Duration(minutes: 2), (_) => unawaited(reconcile()));
  }
  final portal = Portal(
    db,
    fleet,
    origin,
    providers,
    client,
    token,
    (env['DEN_CLOUD_ADMINS'] ?? '').split(',').toSet(),
    int.parse(need('DEN_CLOUD_CREDITS')),
    policy: policy,
    billing: billing,
    expansion: expansion,
    refunds: env['DEN_WEB_REFUNDS'] == '1',
  );
  final server = await shelf.serve(
    portal.handle,
    InternetAddress.loopbackIPv4,
    int.parse(env['DEN_CLOUD_PORT'] ?? '9411'),
  );
  stdout.writeln('Den Cloud is listening on loopback port ${server.port}');
  bool running = false;
  Future<void> refresh() async {
    if (billing == null || running) return;
    running = true;
    try {
      for (final u in db.rows('SELECT id,customer FROM users WHERE customer IS NOT NULL')) {
        try {
          await billing.refresh(u['id'], u['customer']);
        } on Object {
          stderr.writeln('Payment reconciliation deferred');
        }
      }
    } finally {
      running = false;
    }
  }

  unawaited(refresh());
  Timer.periodic(const Duration(minutes: 15), (_) => unawaited(refresh()));
}
