import 'dart:convert';
import 'dart:io';
import 'package:den_cloud/enrollment.dart';
import 'package:den_cloud/portal.dart';
import 'package:den_cloud/services.dart';
import 'package:den_cloud/store.dart';
import 'package:den_hub/den_hub.dart';
import 'package:den_core/den_core.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf.dart';
import 'package:sqlite3/sqlite3.dart';
import 'package:test/test.dart';

void main() {
  late Store store;
  late int now;
  late String token, owner, csrf;
  const origin = 'https://accounts.test';
  const node = 'us.test';
  const google = OidcIdentity(provider: 'google', sub: 'abc', email: 'alex@example.test');
  const apple = OidcIdentity(provider: 'apple', sub: 'xyz', email: 'alex@example.test');
  final policy = Enrollment(
    'Den Test',
    'help@example.test',
    'https://example.test/terms',
    'https://example.test/privacy',
    'v1',
    {pkceChallenge('a' * 43), pkceChallenge('b' * 43)},
  );
  RecordMap grant(String letter) => {
    'digest': pkceChallenge(letter * 43),
    'revision': policy.revision,
    'accepted': now,
  };
  String enroll(OidcIdentity who, String code) => store.login(who, policy: policy, registration: grant(code));
  setUp(() {
    now = 1800000000000;
    store = Store(sqlite3.openInMemory(), () => now);
    token = enroll(google, 'a');
    final u = store.session(token)!;
    owner = u['id'];
    csrf = u['csrf'];
    store.run('INSERT INTO nodes(name,capacity) VALUES(?,?)', [node, 2]);
  });
  tearDown(() => store.db.close());
  Portal portal(http.Client c, {String admins = ''}) =>
      Portal(store, Fleet({}, c), origin, SignInProviders(), c, 's' * 40, {admins}, 10);
  Request post(String path, Map<String, String> fields) => Request(
    'POST',
    Uri.parse('$origin/$path'),
    headers: {'cookie': '__Host-den=$token', 'origin': origin, 'content-type': 'application/x-www-form-urlencoded'},
    body: Uri(queryParameters: {'csrf': csrf, ...fields}).query,
  );
  test('unknown identities cannot sign in, spent codes cannot be replayed or link accounts', () {
    expect(() => store.login(apple), throwsA(isA<Notice>()));
    expect(() => store.login(apple, policy: policy, registration: grant('a')), throwsA(isA<Notice>()));
    expect(
      () => store.login(apple, policy: policy, registration: {...grant('b'), 'revision': 'old'}),
      throwsA(isA<Notice>()),
    );
    expect(
      () => store.login(apple, policy: policy, registration: {...grant('b'), 'accepted': now - 600000}),
      throwsA(isA<Notice>()),
    );
    expect(store.rows('SELECT * FROM users'), hasLength(1));
    expect(store.session(store.login(google))!['id'], owner);
    expect(store.session(enroll(apple, 'b'))!['id'], isNot(owner));
  });
  test('registration checks adult, documents, same origin and code before contacting provider', () async {
    final client = MockClient((r) async => fail('unexpected network'));
    final api = Portal(store, Fleet({}, client), origin, SignInProviders(), client, 's' * 40, {}, 10, policy: policy);
    final fields = {
      'terms': 'yes',
      'notice': 'yes',
      'age': 'adult',
      'revision': policy.revision,
      'invite': 'b' * 43,
      'provider': 'google',
    };
    for (final key in fields.keys.where((k) => k != 'provider')) {
      expect((await api.handle(post('register', {...fields, key: 'no'}))).statusCode, 403, reason: key);
    }
    expect((await portal(client).handle(post('register', fields))).statusCode, 403);
    expect(
      (await api.handle(
        Request(
          'POST',
          Uri.parse('$origin/register'),
          headers: {'content-type': 'application/x-www-form-urlencoded', 'origin': 'https://foreign.test'},
          body: Uri(queryParameters: fields).query,
        ),
      )).statusCode,
      403,
    );
    expect(store.rows('SELECT * FROM flows'), isEmpty);
    for (final path in ['delete-account', 'privacy', 'register']) {
      final page = await api.handle(Request('GET', Uri.parse('$origin/$path')));
      expect(page.statusCode, 200);
      expect(await page.readAsString(), contains('help@example.test'));
    }
  });
  test('account download excludes secrets and unrelated families, requests are deduplicated', () async {
    final api = portal(MockClient((r) async => fail('unexpected network')));
    store.reserve(owner, 'Own family', 'private-request', {node});
    final other = store.session(enroll(apple, 'b'))!;
    store.reserve(other['id'], 'Other household', 'request', {node});
    expect((await api.handle(post('export', {'csrf': 'wrong'}))).statusCode, 403);
    for (final kind in ['deletion', 'deletion', 'restriction', 'correction']) {
      expect((await api.handle(post('support', {'kind': kind}))).headers['location'], '/privacy');
    }
    final result = await api.handle(post('export', {'owner': other['id']}));
    expect(result.headers['cache-control'], 'no-store');
    final text = await result.readAsString();
    final data = jsonDecode(text);
    expect(data['registration']['version'], 'v1');
    expect(data['requests'], hasLength(3));
    expect(data['shortcuts'].single['label'], 'Own family');
    for (final value in [csrf, token, 'private-request', 'Other household', other['id'], pkceChallenge('a' * 43)]) {
      expect(text, isNot(contains(value)));
    }
    expect((await api.handle(post('erase', {'confirm': 'DELETE'}))).statusCode, 400);
    expect(store.session(token), isNotNull);
  });
  test('unused account erasure needs a fresh session and explicit confirmation and invalidates all sessions', () async {
    final api = portal(MockClient((r) async => fail('unexpected network')));
    expect((await api.handle(post('erase', {}))).statusCode, 403);
    now += 300000;
    expect((await api.handle(post('erase', {'confirm': 'DELETE'}))).statusCode, 403);
    final old = token;
    token = store.login(google);
    csrf = store.session(token)!['csrf'];
    expect((await api.handle(post('erase', {'confirm': 'DELETE'}))).statusCode, 200);
    expect(store.session(old), isNull);
    expect(store.session(token), isNull);
    for (final table in ['receipts', 'sessions', 'users']) {
      expect(store.rows('SELECT * FROM $table'), isEmpty);
    }
    expect(() => enroll(google, 'a'), throwsA(isA<Notice>()));
  });
  test('operators can reach older and newer requests without exposing billing identifiers', () async {
    final api = portal(MockClient((r) async => fail('unexpected network')), admins: 'google:abc');
    for (var i = 1; i <= 51; i++) {
      store.run("INSERT INTO users(id,provider,subject,email,customer) VALUES(?,'google',?,?,?)", [
        'id$i',
        'test$i',
        'u$i@example.test',
        'cus_private$i',
      ]);
      store.run("INSERT INTO jobs(owner,kind,opened) VALUES(?,'access',?)", ['id$i', now]);
    }
    Future<String> reviews(String query) async => (await api.handle(
      Request('GET', Uri.parse('$origin/admin$query'), headers: {'cookie': '__Host-den=$token'}),
    )).readAsString();
    final first = await reviews('');
    expect(first, contains('Pending reviews (51)'));
    expect(first, contains('/admin?after=50'));
    expect(first, isNot(contains('cus_private')));
    expect(first, isNot(contains('#51 · access')));
    expect(await reviews('?after=50'), contains('#51 · access'));
  });
  test('an interrupted billing setup requires review even without a customer ID', () async {
    final billing = Billing(store, MockClient((r) async => http.Response('', 503)), 'test', 'price', origin);
    final attempt = billing.session(store.session(token)!);
    expect(store.canErase(owner), isFalse);
    await expectLater(attempt, throwsA(isA<Notice>()));
    expect(store.canErase(owner), isFalse);
  });
  test('housekeeping prunes transient state across restart without expiring active records', () {
    store.run("INSERT INTO flows VALUES('a','b','c','d','e',?)", [now + 600000]);
    store.run("INSERT INTO registrations VALUES('a','digest','version',?)", [now]);
    store.run("INSERT INTO credits VALUES(?,'2000-01',4)", [owner]);
    store.run("INSERT INTO credits VALUES(?,?,2)", [owner, store.month]);
    now += 600000;
    Store(store.db, () => now).prune();
    for (final table in ['flows', 'registrations']) {
      expect(store.rows('SELECT * FROM $table'), isEmpty);
    }
    expect(store.rows('SELECT * FROM credits'), hasLength(1));
    expect(store.used(owner), 2);
    expect(store.session(token), isNotNull);
    now += 86400000;
    store.prune();
    expect(store.rows('SELECT * FROM sessions'), isEmpty);
  });
  test('matching emails never link accounts and a revoked session stays revoked', () {
    expect(store.session(enroll(apple, 'b'))!['id'], isNot(owner));
    final other = store.login(google);
    expect(store.session(other)!['id'], owner);
    store.operate('admin', 'reset', owner, 'Ticket 18');
    expect(store.session(token), isNull);
    expect(store.session(other), isNull);
  });
  test('capacity, retries, promotion expiry and a shared AI budget', () {
    final a = store.reserve(owner, 'Smith', 'key', {node});
    expect(store.reserve(owner, 'Smith', 'key', {node})['url'], a['url']);
    expect(() => store.reserve(owner, 'Next', 'key2', {node}), throwsA(isA<Notice>()));
    expect(() => store.permit(a['url'], false, 1), throwsA(isA<Notice>()));
    store.operate('admin', 'promo', owner, 'Beta access');
    final b = store.reserve(owner, 'Next', 'key2', {node});
    store.permit(a['url'], true, 1);
    expect(() => store.permit(b['url'], true, 1), throwsA(isA<Notice>()));
    expect(() => store.reserve(owner, 'Extra', 'key3', {node}), throwsA(isA<Notice>()));
    now += 31 * 86400000;
    expect(() => store.permit(a['url'], false, 1), throwsA(isA<Notice>()));
    expect(store.used(owner), 0);
    expect(store.nodes().single['filled'], 2);
  });
  test('placement skips draining and unreachable servers', () {
    store.run("INSERT INTO nodes(name,capacity) VALUES('west.test',3)");
    store.operate('admin', 'drain', node, 'Maintenance');
    expect(() => store.reserve(owner, 'Home', 'a', {node}), throwsA(isA<Notice>()));
    expect(store.reserve(owner, 'Home', 'a', {node, 'west.test'})['node'], 'west.test');
  });
  test('csrf, operator access, account isolation and no forged checkout', () async {
    final client = MockClient((r) async => fail('unexpected network'));
    final api = portal(client);
    expect((await api.handle(post('logout', {'csrf': 'wrong'}))).statusCode, 403);
    expect((await api.handle(post('operate', {'command': 'drain', 'target': node, 'reason': 'demo'}))).statusCode, 403);
    expect((await api.handle(post('open', {'url': 'https://notmine.test'}))).statusCode, 404);
    expect((await api.handle(post('internal/permit', {}))).statusCode, 403);
    expect(
      (await api.handle(
        Request('GET', Uri.parse('$origin/return'), headers: {'cookie': '__Host-den=$token'}),
      )).statusCode,
      404,
    );
    expect(store.plus(store.session(token)!), isFalse);
    expect(
      (await portal(
        client,
        admins: 'google:abc',
      ).handle(post('operate', {'command': 'drain', 'target': node, 'reason': 'demo'}))).statusCode,
      303,
    );
    expect(store.nodes().single['accepting'], 0);
    expect((await api.handle(post('support', {'kind': 'refund'}))).statusCode, 303);
    expect((await api.handle(post('support', {'kind': 'refund'}))).statusCode, 303);
    expect(store.rows('SELECT * FROM jobs'), hasLength(1));
  });
  test('only the configured price grants time, cancellation removes it', () async {
    var status = 'active', price = 'wrong';
    final billing = Billing(
      store,
      MockClient(
        (r) async => http.Response(
          jsonEncode({
            'data': [
              {
                'customer': 'cus_1',
                'status': status,
                'current_period_end': now ~/ 1000 + 100,
                'items': {
                  'data': [
                    {
                      'price': {'id': price},
                    },
                  ],
                },
              },
            ],
          }),
          200,
        ),
      ),
      'test',
      'price_1',
      origin,
    );
    store.run("UPDATE users SET customer='cus_1'");
    await billing.refresh(owner, 'cus_1');
    expect(store.plus(store.session(token)!), isFalse);
    price = 'price_1';
    await billing.refresh(owner, 'cus_1');
    expect(store.plus(store.session(token)!), isTrue);
    status = 'canceled';
    await billing.refresh(owner, 'cus_1');
    expect(store.plus(store.session(token)!), isFalse);
  });
  test('refund confirms customer, price, amount and ticket once', () async {
    store.run("UPDATE users SET customer='cus_1'");
    store.run("INSERT INTO jobs(owner,kind,opened) VALUES(?,'refund',?)", [owner, now]);
    var refunds = 0;
    var customer = 'cus_other';
    final client = MockClient((r) async {
      if (r.url.path == '/v1/refunds') {
        refunds++;
        expect(r.headers['idempotency-key'], 'den-refund-1-ch_abc');
        expect(r.bodyFields['charge'], 'ch_abc');
        return http.Response(jsonEncode({'status': 'succeeded', 'id': 're_a', 'charge': 'ch_abc', 'amount': 500}), 200);
      }
      return http.Response(
        jsonEncode({
          'id': 'ch_abc',
          'paid': true,
          'customer': customer,
          'amount': 500,
          'amount_refunded': 0,
          'currency': 'usd',
          'disputed': false,
          'invoice': {
            'customer': customer,
            'status': 'paid',
            'amount_paid': 500,
            'lines': {
              'has_more': false,
              'data': [
                {
                  'price': {'id': 'plan'},
                },
              ],
            },
          },
        }),
        200,
      );
    });
    final billing = Billing(store, client, 'test', 'plan', origin);
    await expectLater(billing.refund('admin', '1', 'ch_abc', '500 usd'), throwsA(isA<Notice>()));
    customer = 'cus_1';
    await expectLater(billing.refund('admin', '1', 'ch_abc', '900 usd'), throwsA(isA<Notice>()));
    expect(refunds, 0);
    await billing.refund('admin', '1', 'ch_abc', '500 usd');
    await expectLater(billing.refund('admin', '1', 'ch_abc', '500 usd'), throwsA(isA<Notice>()));
    expect(refunds, 1);
  });
  test('deployment is limited to configured nodes and waits for readiness', () async {
    var launched = 0;
    final c = MockClient((r) async {
      launched++;
      expect(jsonDecode(r.body)['node'], 'west.test');
      return http.Response('', 202);
    });
    final expansion = Expansion(store, Fleet({}, c), Uri.parse('https://example.test/new'), 's' * 40, {'west.test'});
    await expectLater(expansion.launch('unknown', 'operator', 'Capacity'), throwsA(isA<Notice>()));
    await expansion.launch('west.test', 'operator', 'Capacity');
    expect(expansion.status('west.test'), 'requested');
    await expectLater(expansion.launch('west.test', 'operator', 'Capacity'), throwsA(isA<Notice>()));
    expect(launched, 1);
  });
  test('browser login flow is bound to the initiating browser, with a nonce and PKCE', () async {
    final c = MockClient(
      (r) async => http.Response(
        jsonEncode({
          'issuer': 'https://accounts.google.com',
          'authorization_endpoint': 'https://accounts.google.com/o/oauth2/v2/auth',
          'token_endpoint': 'https://oauth2.googleapis.com/token',
          'jwks_uri': 'https://www.googleapis.com/oauth2/v3/certs',
        }),
        200,
        headers: {'content-type': 'application/json'},
      ),
    );
    final api = Portal(
      store,
      Fleet({}, c),
      origin,
      SignInProviders(
        google: OidcProvider.google(clientId: 'test', clientSecret: 'test'),
      ),
      c,
      's' * 40,
      {},
      20,
      policy: policy,
    );
    final signup = await api.handle(
      post('register', {
        'provider': 'google',
        'age': 'adult',
        'terms': 'yes',
        'notice': 'yes',
        'revision': policy.revision,
        'invite': 'b' * 43,
      }),
    );
    expect(signup.statusCode, 302);
    final state = Uri.parse(signup.headers['location']!).queryParameters['state'];
    expect(store.one('SELECT digest FROM registrations WHERE state=?', [state])!['digest'], pkceChallenge('b' * 43));
    final start = await api.handle(Request('GET', Uri.parse('$origin/login/google')));
    expect(start.statusCode, 302);
    final parameters = Uri.parse(start.headers['location']!).queryParameters;
    expect(parameters['code_challenge_method'], 'S256');
    expect(parameters['nonce'], isNotEmpty);
    expect(start.headers['set-cookie'], contains('HttpOnly'));
    final wrong = await api.handle(
      Request('GET', Uri.parse('$origin/callback?state=${parameters["state"]}&code=test')),
    );
    expect(wrong.statusCode, 403);
  });
  test('real Den host provisions one tenant and resumes the same setup', () async {
    final dir = await Directory.systemTemp.createTemp('cloud-test');
    final opened = <Den>[];
    final log = HubLog(level: LogLevel.error, sink: (_) {});
    final host = await DenHost.start(
      HostConfig(
        port: 0,
        host: InternetAddress.loopbackIPv4,
        log: log,
        dataDir: dir.path,
        single: false,
        createLog: (l) async {
          final den = await Den.open(storage: MemoryStorage(), keys: await DeviceKeys.generate());
          opened.add(den);
          return (den: den, config: HubConfig(mdns: false, publicUrl: l.publicUrl, log: log), close: () async {});
        },
      ),
    );
    final client = http.Client();
    addTearDown(() async {
      client.close();
      await host.stop();
      for (final d in opened) {
        await d.close();
      }
      await dir.delete(recursive: true);
    });
    final fleet = Fleet({node: Node(host.port, dir.path)}, client);
    final api = Portal(store, fleet, origin, SignInProviders(), client, 's' * 40, {}, 10);
    final r = await api.handle(post('create', {'request': 'one', 'label': 'Kitchen'}));
    expect(r.statusCode, 303, reason: await r.readAsString());
    final link = Uri.parse(r.headers['location']!);
    expect(link.pathSegments.first, 'setup');
    expect(link.pathSegments.last, opened.single.deviceId);
    final base = 'http://127.0.0.1:${host.port}/api/v1/host';
    final headers = {DenHost.secretHeader: HostState.readCliSecret(dir.path)!, 'content-type': 'application/json'};
    expect((await client.get(Uri.parse('$base/health'))).statusCode, 403);
    final health = await client.get(Uri.parse('$base/health'), headers: headers);
    expect(jsonDecode(health.body), {'online': true});
    final absent = await client.post(
      Uri.parse('$base/lookup'),
      headers: headers,
      body: jsonEncode({'public_url': 'https://other.test'}),
    );
    expect(jsonDecode(absent.body), {'state': 'absent'});
    final retry = await api.handle(post('open', {'url': link.origin}));
    expect(retry.headers['location'], link.toString());
    expect(opened, hasLength(1));
  }, timeout: const Timeout(Duration(seconds: 90)));
}
