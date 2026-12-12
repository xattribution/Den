import 'dart:convert';
import 'package:den_hub/den_hub.dart';
import 'package:http/http.dart' as http;
import 'store.dart';

class Node {
  final int port;
  final String data;
  Node(this.port, this.data);
}

/// The host admin secret stays on the machine. Never accept a network
/// address or a filesystem path from the customer or the admin browser.
class Fleet {
  final Map<String, Node> nodes;
  final http.Client client;
  Fleet(this.nodes, this.client);
  Future<Map> _call(Node node, String action, [String? url]) async {
    final secret = HostState.readCliSecret(node.data);
    if (secret == null || secret.isEmpty) throw Notice('This server is starting. Try again soon.', 503);
    final request =
        http.Request(url == null ? 'GET' : 'POST', Uri.parse('http://127.0.0.1:${node.port}/api/v1/host/$action'))
          ..followRedirects = false
          ..headers[DenHost.secretHeader] = secret;
    if (url != null) {
      request.headers['content-type'] = 'application/json';
      request.body = jsonEncode({'public_url': url});
    }
    final r = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 15)),
    ).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200 && r.statusCode != 201) {
      throw Notice('Your space is reserved. Try opening it again shortly.', 503);
    }
    return jsonDecode(r.body) as Map;
  }

  Future<Set<String>> healthy() async {
    final online = <String>{};
    await Future.wait(
      nodes.entries.map((e) async {
        try {
          if ((await _call(e.value, 'health'))['online'] == true) online.add(e.key);
        } on Object {
          /* Skip unresponsive hosts. */
        }
      }),
    );
    return online;
  }

  Future<Uri> open(RecordMap home, Store store) async {
    final url = home['url'] as String;
    final node = nodes[home['node']];
    if (node == null) throw Notice('Server under maintenance.', 503);
    final snapshot = await _call(node, 'lookup', url);
    final Map log;
    switch (snapshot['state']) {
      case 'attached':
        log = snapshot;
      case 'absent' when home['device'] == null:
        log = await _call(node, 'families', url);
      case 'waiting':
        throw Notice('Your family is still loading. Please try again.', 503);
      default:
        throw Notice('Your existing server is unavailable. Contact support.', 503);
    }
    if (log['public_url'] != url && log['public_url'] != '$url/') throw Notice('Server address mismatch.', 503);
    final device = log['device'];
    if (device is! String || device.isEmpty) throw Notice('Waiting for a server identity.', 503);
    store.run('UPDATE homes SET device=? WHERE url=? AND (device IS NULL OR device=?)', [device, url, device]);
    if (store.db.updatedRows != 1) throw Notice('The server identity changed. Contact support.', 503);
    if (log['ready'] == true || log['family'] != null) return Uri.parse(url);
    if (log['setup_code'] == null || log['device'] == null) throw Notice('Still preparing your family.', 503);
    return setupLink(Uri.parse(url), log['setup_code'], log['device']);
  }
}

/// Only server-to-server reads of the configured Stripe price grant access.
/// Customer creation is idempotent. A redirect alone grants nothing.
class Billing {
  final Store store;
  final http.Client client;
  final String key, price, origin;
  Billing(this.store, this.client, this.key, this.price, this.origin);
  Future<Map> _stripe(String path, {Map<String, String>? body, String? idempotency}) async {
    final uri = Uri.parse('https://api.stripe.com/v1/$path');
    final request = http.Request(body == null ? 'GET' : 'POST', uri)
      ..followRedirects = false
      ..headers['authorization'] = 'Bearer $key'
      ..headers['stripe-version'] = '2024-06-20';
    if (body != null) request.bodyFields = body;
    if (idempotency != null) request.headers['idempotency-key'] = idempotency;
    final r = await http.Response.fromStream(
      await client.send(request).timeout(const Duration(seconds: 10)),
    ).timeout(const Duration(seconds: 10));
    if (r.statusCode != 200) throw Notice('Billing is unavailable. Your family is still here.', 503);
    return jsonDecode(r.body) as Map;
  }

  Future<bool> refresh(String owner, String customer) async {
    final result = await _stripe('subscriptions?customer=${Uri.encodeQueryComponent(customer)}&status=all&limit=100');
    var until = 0;
    var existing = false;
    for (final s in result['data'] as List) {
      if (s['customer'] != customer || !(s['items']['data'] as List).any((i) => i['price']['id'] == price)) continue;
      if (!['canceled', 'incomplete_expired'].contains(s['status'])) existing = true;
      if (['active', 'trialing'].contains(s['status'])) {
        final end = (s['current_period_end'] as int) * 1000;
        if (end > until) until = end;
      }
    }
    store.run('UPDATE users SET paid=? WHERE id=? AND customer=?', [until, owner, customer]);
    return existing;
  }

  /// Full web refunds only, for a single paid invoice on the configured plan.
  /// The charge is re-read on confirmation and bound to this support ticket.
  Future<({int amount, String currency})> review(String customer, String charge) async {
    if (!RegExp(r'^ch_[A-Za-z0-9]+$').hasMatch(charge)) throw Notice('Enter a Stripe charge ID.');
    final c = await _stripe('charges/$charge?expand[]=invoice');
    final invoice = c['invoice'];
    if (c['id'] != charge ||
        c['customer'] != customer ||
        c['paid'] != true ||
        c['disputed'] != false ||
        c['amount_refunded'] != 0 ||
        invoice is! Map ||
        invoice['customer'] != customer ||
        invoice['status'] != 'paid' ||
        invoice['amount_paid'] != c['amount'] ||
        invoice['lines']['has_more'] != false ||
        (invoice['lines']['data'] as List).length != 1 ||
        invoice['lines']['data'][0]['price']['id'] != price) {
      throw Notice('This charge needs manual review.');
    }
    return (amount: c['amount'] as int, currency: c['currency'] as String);
  }

  Future<void> refund(String actor, String job, String charge, String confirmation) async {
    final row = store.one(
      "SELECT j.owner,u.customer FROM jobs j JOIN users u ON u.id=j.owner WHERE j.id=? AND j.state='open' AND j.kind='refund'",
      [job],
    );
    if (row == null || row['owner'] == actor || row['customer'] == null) throw Notice('No eligible refund request.');
    final money = await review(row['customer'], charge);
    if (confirmation != '${money.amount} ${money.currency}') throw Notice('Amount changed. Review again.');
    store.run("UPDATE jobs SET state='submitting-'||id WHERE id=? AND state='open'", [job]);
    if (store.db.updatedRows != 1) throw Notice('Already submitted.');
    store.audit(actor, 'refund requested', job, charge);
    final result = await _stripe(
      'refunds',
      body: {'charge': charge, 'amount': '${money.amount}', 'reason': 'requested_by_customer'},
      idempotency: 'den-refund-$job-$charge',
    );
    final done = result['status'] == 'succeeded' && result['charge'] == charge && result['amount'] == money.amount;
    store.run('UPDATE jobs SET state=? WHERE id=?', [done ? 'closed-$job' : 'review-$job', job]);
    store.audit(actor, done ? 'refunded' : 'check provider', job, '${result["id"]}');
  }

  Future<Uri> session(RecordMap user) async {
    final id = user['id'] as String;
    var customer = user['customer'] as String?;
    if (customer == null) {
      // A timeout can leave a remote customer without a local customer ID.
      // Require manual reconciliation before erasure even in that case.
      store.run('INSERT OR IGNORE INTO billing_attempts VALUES(?)', [id]);
      final created = await _stripe(
        'customers',
        body: {'email': user['email'] as String, 'metadata[den]': id},
        idempotency: 'account-$id',
      );
      customer = created['id'] as String;
      store.run('UPDATE users SET customer=? WHERE id=? AND customer IS NULL', [customer, id]);
      customer = store.one('SELECT customer FROM users WHERE id=?', [id])!['customer'] as String;
    }
    final subscribed = await refresh(id, customer);
    final session = subscribed
        ? await _stripe('billing_portal/sessions', body: {'customer': customer, 'return_url': '$origin/return'})
        : await _stripe(
            'checkout/sessions',
            body: {
              'mode': 'subscription',
              'customer': customer,
              'line_items[0][price]': price,
              'line_items[0][quantity]': '1',
              'allow_promotion_codes': 'true',
              'success_url': '$origin/return',
              'cancel_url': '$origin/',
            },
            idempotency: 'checkout-$id-${store.now ~/ 86400000}',
          );
    final link = Uri.parse(session['url'] as String);
    if (link.scheme != 'https' || !{'billing.stripe.com', 'checkout.stripe.com'}.contains(link.host)) {
      throw Notice('Billing link unavailable.', 503);
    }
    return link;
  }
}

/// A bounded deployment adapter. Only an operator-configured standby domain
/// can be started. A successful submission is not a readiness signal.
class Expansion {
  final Store db;
  final Fleet fleet;
  final Uri endpoint;
  final String secret;
  final Set<String> standby;
  Expansion(this.db, this.fleet, this.endpoint, this.secret, this.standby) {
    if (endpoint.scheme != 'https' || endpoint.userInfo.isNotEmpty || secret.length < 32) {
      throw StateError('Invalid fleet hook');
    }
    db.run('CREATE TABLE IF NOT EXISTS launches(name TEXT PRIMARY KEY,state TEXT,request TEXT)');
    for (final name in standby) {
      db.run("INSERT OR IGNORE INTO launches VALUES(?,'standby',?)", [name, randomToken()]);
    }
  }
  String? status(String name) => db.one('SELECT state FROM launches WHERE name=?', [name])?['state'] as String?;
  Future<void> launch(String name, String actor, String note) async {
    if (!standby.contains(name) || note.trim().length < 4 || note.length > 200) {
      throw Notice('Choose an available standby and give a reason.');
    }
    db.run("UPDATE launches SET state='requested' WHERE name=? AND state='standby'", [name]);
    if (db.db.updatedRows != 1) throw Notice('Already requested.');
    final key = db.one('SELECT request FROM launches WHERE name=?', [name])!['request'];
    db.audit(actor, 'request deployment', name, note);
    try {
      final r = http.Request('POST', endpoint)
        ..followRedirects = false
        ..headers.addAll({
          'authorization': 'Bearer $secret',
          'idempotency-key': key,
          'content-type': 'application/json',
        })
        ..body = jsonEncode({'node': name, 'request': key});
      final response = await http.Response.fromStream(
        await fleet.client.send(r).timeout(const Duration(seconds: 15)),
      ).timeout(const Duration(seconds: 10));
      if (![200, 201, 202, 204].contains(response.statusCode)) throw Notice('Deployment not accepted.', 503);
    } on Object {
      db.run("UPDATE launches SET state='standby' WHERE name=? AND state='requested'", [name]);
      db.audit(actor, 'deployment unconfirmed', name);
      throw Notice('Deployment unconfirmed. Check the operator before retrying.', 503);
    }
  }

  Future<void> reconcile({required bool automatic}) async {
    final online = await fleet.healthy();
    for (final name in standby.where(online.contains)) {
      if (status(name) != 'ready') {
        db.run("UPDATE launches SET state='ready' WHERE name=?", [name]);
        db.audit('fleet', 'ready', name);
      }
    }
    if (!automatic || standby.any((n) => status(n) == 'requested')) return;
    final active = db.nodes().where((n) => online.contains(n['name']) && n['accepting'] == 1);
    final capacity = active.fold<int>(0, (v, n) => v + (n['capacity'] as int));
    final filled = active.fold<int>(0, (v, n) => v + (n['filled'] as int));
    final next = standby.where((n) => status(n) == 'standby').firstOrNull;
    if (next != null && capacity > 0 && filled * 5 >= capacity * 4) await launch(next, 'fleet', '80 percent allocated');
  }
}
