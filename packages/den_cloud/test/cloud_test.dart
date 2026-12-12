import 'dart:convert';
import 'dart:io';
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
  setUp(() {
    now = 1800000000000;
    store = Store(sqlite3.openInMemory(), () => now);
    token = store.login(google);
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
  test('matching emails never link accounts and a revoked session stays revoked', () {
    expect(store.session(store.login(apple))!['id'], isNot(owner));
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
    );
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
    final retry = await api.handle(post('open', {'url': link.origin}));
    expect(retry.headers['location'], link.toString());
    expect(opened, hasLength(1));
  });
}
