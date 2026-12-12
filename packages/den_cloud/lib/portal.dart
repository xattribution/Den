import 'dart:convert';
import 'package:den_hub/den_hub.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';
import 'store.dart';
import 'services.dart';

String esc(Object? value) => const HtmlEscape().convert('$value');
String cookie(String name, String value, int age, {bool flow = false}) =>
    '__Host-$name=$value; Path=/; HttpOnly; Secure; Max-Age=$age; SameSite=${flow ? "None" : "Lax"}';
String readCookie(Request r, String name) {
  final prefix = '__Host-$name=';
  return (r.headers['cookie'] ?? '')
          .split(';')
          .map((x) => x.trim())
          .where((s) => s.startsWith(prefix))
          .firstOrNull
          ?.substring(prefix.length) ??
      '';
}

String field(String name, String value) => '<input type="hidden" name="$name" value="${esc(value)}">';
String form(String path, String label, String csrf, [String extra = '']) =>
    '<form action="/$path" method="post">${field("csrf", csrf)}$extra<button>${esc(label)}</button></form>';

Response page(String title, String html, [int status = 200]) => Response(
  status,
  headers: {'content-type': 'text/html; charset=utf-8'},
  body:
      '''<!doctype html>
<html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(title)} · Den</title><style>
*{box-sizing:border-box}body{background:#f5f5f0;color:#162e28;margin:auto;padding:30px 18px 80px;font:17px/1.5 system-ui;max-width:680px}
header,.line{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}
header strong{font-size:28px;letter-spacing:-1px}main{overflow-wrap:anywhere}h1{font-size:clamp(28px,6vw,40px);line-height:1.1;letter-spacing:-1px;margin:38px 0 18px}h2{font-size:21px;margin:0 0 8px}
section{background:white;padding:22px;margin:14px 0;border-radius:20px}
p{margin:6px 0 14px}small{color:#48645e}a{color:#13493d}form{display:flex;gap:8px;flex-wrap:wrap;margin:9px 0}
input,button,.action{border-radius:12px;font:inherit;min-height:48px;padding:11px 15px}
input{min-width:0;flex:1 1 140px;border:1px solid #7a9289}button,.action{background:#153d33;color:white;border:none;cursor:pointer;text-align:center;text-decoration:none;font-weight:600}
.action{display:block;margin:10px 0}.line{border-top:1px solid #eee;padding:10px 0}details{margin:20px 0}summary{cursor:pointer;font-weight:600}progress{width:100%;accent-color:#198365}
</style><header><strong>Den</strong><a href="/">My account</a></header><main><h1>${esc(title)}</h1>$html</main></html>''',
);

class Portal {
  final Store db;
  final Fleet fleet;
  final String origin, token;
  final SignInProviders providers;
  final http.Client client;
  final Set<String> admins;
  final int allowance;
  final Billing? billing;
  final Expansion? expansion;
  final bool refunds;
  Portal(
    this.db,
    this.fleet,
    this.origin,
    this.providers,
    this.client,
    this.token,
    this.admins,
    this.allowance, {
    this.billing,
    this.expansion,
    this.refunds = false,
  });
  bool admin(RecordMap u) => admins.contains('${u["provider"]}:${u["subject"]}');
  Future<Response> handle(Request r) async {
    Response out;
    try {
      out = await route(r);
    } on Notice catch (e) {
      out = page('One more step', '<p>${esc(e.message)}</p><a href="/">Back to Den</a>', e.status);
    } on OidcRefused {
      out = page('Sign-in didn’t finish', '<a href="/">Try again</a>', 403);
    } on Object {
      out = page('Please try again', '<a href="/">Return to Den</a>', 503);
    }
    return out.change(
      headers: {
        'cache-control': 'no-store',
        'referrer-policy': 'no-referrer',
        'x-content-type-options': 'nosniff',
        'content-security-policy':
            "default-src 'none'; style-src 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'self' https:",
      },
    );
  }

  Future<Map<String, String>> fields(Request r) async {
    if (r.headers['content-type']?.split(';').first != 'application/x-www-form-urlencoded') {
      throw Notice('Form required.', 415);
    }
    final bytes = <int>[];
    await for (final chunk in r.read()) {
      if (bytes.length + chunk.length > 16384) throw Notice('Too large.', 413);
      bytes.addAll(chunk);
    }
    return Uri.splitQueryString(utf8.decode(bytes));
  }

  Future<Response> route(Request r) async {
    final path = r.url.path;
    final post = r.method == 'POST';
    if (!post && r.method != 'GET') throw Notice('Method not allowed.', 405);
    if (path == 'internal/permit' && post) {
      if (token.length < 32 || r.headers['authorization'] != 'Bearer $token') throw Notice('Forbidden.', 403);
      final f = await fields(r);
      db.permit(f['url'] ?? '', f['action'] == 'model', allowance);
      return Response.ok('ok');
    }
    final f = post ? await fields(r) : r.url.queryParameters;
    if (path.startsWith('login/') && !post) {
      final p = providers.byId(path.substring(6));
      if (p == null) throw Notice('Sign-in unavailable.');
      final state = randomToken(), browser = randomToken(), nonce = randomToken(), verifier = randomToken();
      final endpoints = await p.endpoints(client, db.now);
      db.run('DELETE FROM flows WHERE expires<=?', [db.now]);
      if (db.one('SELECT count(*) n FROM flows')!['n'] >= 5000) throw Notice('Please try again later.', 429);
      db.run('INSERT INTO flows VALUES(?,?,?,?,?,?)', [
        state,
        pkceChallenge(browser),
        p.id,
        nonce,
        verifier,
        db.now + 600000,
      ]);
      return Response.found(
        p.authorizeUrl(
          endpoints,
          redirectUri: '$origin/callback',
          state: state,
          nonce: nonce,
          challenge: pkceChallenge(verifier),
        ),
        headers: {'set-cookie': cookie('flow', browser, 600, flow: true)},
      );
    }
    if (path == 'callback') {
      final flow = db.one('SELECT * FROM flows WHERE state=? AND browser=? AND expires>?', [
        f['state'],
        pkceChallenge(readCookie(r, 'flow')),
        db.now,
      ]);
      if (flow == null || f['code'] == null) throw Notice('Sign in again from this browser.', 403);
      final p = providers.byId(flow['provider'])!;
      if (p.formPost != post) throw Notice('Invalid callback.', 403);
      db.run('DELETE FROM flows WHERE state=?', [flow['state']]);
      final jwt = await p.exchange(
        client,
        code: f['code']!,
        verifier: flow['verifier'],
        redirectUri: '$origin/callback',
        now: db.now,
      );
      final who = await p.verify(
        client,
        jwt,
        nonce: flow['nonce'],
        now: db.now,
        acceptPrivateRelay: p.id == appleProvider,
      );
      return Response.seeOther('/', headers: {'set-cookie': cookie('den', db.login(who), 86400)});
    }
    final session = readCookie(r, 'den');
    final u = db.session(session);
    if (u == null) {
      if (post) throw Notice('Please sign in again.', 401);
      return page(
        'Your family, together.',
        """<p>Start a family or come back to one you manage. Use the same sign-in each time.</p><section>
        ${providers.all.map((p) => '<a class="action" href="/login/${p.id}">Continue with ${esc(p.name)}</a>').join()}
        <small>New here? Signing in creates your account. If someone invited you, open their invitation instead.</small></section>""",
      );
    }
    final id = u['id'] as String, csrf = u['csrf'] as String;
    if (post && (r.headers['origin'] != origin || f['csrf'] != csrf)) {
      throw Notice('Reload this page and try again.', 403);
    }
    if (!post) {
      if (path == 'admin' && admin(u)) return operations(u);
      if (path == 'return' && billing != null && u['customer'] != null) {
        await billing!.refresh(id, u['customer']);
        return Response.seeOther('/');
      }
      if (path.isNotEmpty) throw Notice('Page not found.', 404);
      return dashboard(u);
    }
    switch (path) {
      case 'create':
        final online = await fleet.healthy();
        final home = db.reserve(id, f['label'] ?? '', f['request'] ?? '', online);
        return Response.seeOther(await fleet.open(home, db));
      case 'rename':
        final name = f['label']?.trim() ?? '';
        if (name.isEmpty || name.length > 60) throw Notice('Enter a short name.');
        db.run('UPDATE homes SET label=? WHERE owner=? AND url=?', [name, id, f['url']]);
        return Response.seeOther('/');
      case 'open':
        final home = db.one('SELECT * FROM homes WHERE owner=? AND url=?', [id, f['url']]);
        if (home == null) throw Notice('Unknown family.', 404);
        return Response.seeOther(await fleet.open(home, db));
      case 'billing':
        if (billing == null) throw Notice('Billing is not connected.', 503);
        return Response.seeOther(await billing!.session(u));
      case 'logout':
      case 'logout-all':
        if (path == 'logout-all') {
          db.run('DELETE FROM sessions WHERE owner=?', [id]);
        } else {
          db.run('DELETE FROM sessions WHERE digest=?', [pkceChallenge(session)]);
        }
        return Response.seeOther('/', headers: {'set-cookie': cookie('den', '', 0)});
      case 'support':
        final kind = f['kind'];
        if (db.one("SELECT id FROM jobs WHERE owner=? AND kind=? AND state NOT LIKE 'closed-%'", [id, kind]) != null) {
          return Response.seeOther('/');
        }
        if (!{'refund', 'recovery', 'deletion'}.contains(kind)) throw Notice('Invalid request.');
        db.run('INSERT INTO jobs(owner,kind,opened) VALUES(?,?,?)', [id, kind, db.now]);
        return Response.seeOther('/');
      case 'refund-review':
      case 'refund-confirm':
        if (!admin(u) || billing == null || !refunds) throw Notice('Forbidden.', 403);
        final job = f['job'] ?? '', charge = f['charge'] ?? '';
        final ticket = db.one(
          "SELECT j.owner,u.email,u.customer FROM jobs j JOIN users u ON j.owner=u.id WHERE j.id=? AND j.kind='refund' AND j.state='open'",
          [job],
        );
        if (ticket == null || ticket['owner'] == id || ticket['customer'] == null) {
          throw Notice('No eligible refund request.');
        }
        if (path == 'refund-review') {
          final money = await billing!.review(ticket['customer'], charge);
          final confirm = '${money.amount} ${money.currency}';
          return page(
            'Review full refund',
            '<section>${esc(ticket["email"])} · ${esc(charge)}<p>${money.amount} minor units of ${esc(money.currency.toUpperCase())}. This leaves the subscription in place.</p>${form("refund-confirm", "Issue full refund", csrf, field("job", job) + field("charge", charge) + field("confirm", confirm))}</section>',
          );
        }
        await billing!.refund(id, job, charge, f['confirm'] ?? '');
        return Response.seeOther('/admin');
      case 'operate':
        if (!admin(u)) throw Notice('Forbidden.', 403);
        if (f['command'] == 'deploy' && expansion != null) {
          await expansion!.launch(f['target'] ?? '', id, f['reason'] ?? '');
          return Response.seeOther('/admin');
        }
        db.operate(id, f['command'] ?? '', f['target'] ?? '', f['reason'] ?? '');
        return Response.seeOther('/admin');
      default:
        throw Notice('Page not found.', 404);
    }
  }

  Response dashboard(RecordMap u) {
    final id = u['id'] as String, csrf = u['csrf'] as String;
    final homes = db.rows('SELECT * FROM homes WHERE owner=?', [id]);
    final paid = db.plus(u);
    final jobs = db.rows("SELECT kind FROM jobs WHERE owner=? AND state NOT LIKE 'closed-%'", [id]);
    return page(homes.isEmpty ? 'Start your family' : 'Your families', '''
    <small>${esc(u['email'])} · ${paid ? "Den Plus" : "Den Free"}</small>
    <section>
    ${homes.map((h) => '<div class="line"><strong>${esc(h["label"])}</strong>${form("open", "Open", csrf, field("url", h["url"]))}</div><details><summary>Rename shortcut</summary>${form("rename", "Save", csrf, '${field("url", h["url"])}<input name="label" placeholder="Shortcut name" aria-label="Shortcut name" maxlength="60" required>')}</details>').join()}
    ${homes.length < (paid ? 5 : 1) ? form("create", homes.isEmpty ? "Start family" : "Add family", csrf, field('request', randomToken()) + field('label', homes.isEmpty ? 'My family' : 'Family ${homes.length + 1}')) : ""}
    <small>Family access stays protected by your devices. On a new device, use your passkey or a family invite.</small></section>
    <section><h2>${paid ? "Your Plus plan" : "More with Den Plus"}</h2>
    <p>Manage up to five families, share calendars and lists across households, and connect MCP clients.</p>
    <p>$allowance AI requests per month across your families. A conversation can use several requests.</p>
    ${paid ? '<progress value="${db.used(id)}" max="$allowance"></progress><small>${db.used(id)} of $allowance used this month</small>' : ""}
    ${billing == null ? "<small>Checkout is not available yet.</small>" : form("billing", u["customer"] == null ? "Review pricing" : "Billing and plans", csrf)}
    </section><details><summary>Account and support</summary>
    ${form("logout-all", "Sign out all account sessions", csrf)}
    <small>This leaves family devices connected. Remove those in Family.</small>
    ${["recovery", "refund", "deletion"].map((k) => jobs.any((j) => j["kind"] == k) ? "<p>Pending ${esc(k)} request</p>" : form("support", "Request ${esc(k)} review", csrf, field("kind", k))).join()}
    </details>${form("logout", "Sign out", csrf)}${admin(u) ? '<a href="/admin">Operations</a>' : ""}''');
  }

  Response operations(RecordMap u) {
    String control(String action, String target, String label) => form(
      'operate',
      label,
      u['csrf'] as String,
      '${field('command', action)}${field('target', target)}<input aria-label="Reason" name="reason" required minlength="4" maxlength="200" placeholder="Reason or ticket">',
    );
    final out = StringBuffer('<h2>Servers</h2>');
    for (final n in db.nodes()) {
      final on = n['accepting'] == 1;
      final state = expansion?.status(n['name']);
      if (state == 'standby' || state == 'requested') {
        out.write(
          '<section>${esc(n["name"])} · ${esc(state)}${state == "standby" ? control("deploy", n["name"], "Deploy server") : ""}</section>',
        );
        continue;
      }
      out.write(
        '<section><strong>${esc(n["name"])}</strong> · ${n["filled"]} / ${n["capacity"]} families · ${on ? "Accepting" : "Draining"}${control(on ? "drain" : "resume", n["name"], on ? "Pause placement" : "Resume placement")}</section>',
      );
    }
    out.write('<h2>Pending reviews</h2>');
    for (final j in db.rows(
      "SELECT j.*,u.email,u.customer FROM jobs j JOIN users u ON j.owner=u.id WHERE state NOT LIKE 'closed-%' ORDER BY j.id LIMIT 100",
    )) {
      if (refunds && billing != null && j['kind'] == 'refund' && j['state'] == 'open' && j['customer'] != null) {
        out.write(
          form(
            'refund-review',
            'Review refund #${j["id"]}',
            u['csrf'] as String,
            '${field('job', j['id'].toString())}<input name="charge" placeholder="Stripe charge ID" required>',
          ),
        );
      }
      out.write(
        '<section>#${j["id"]} · ${esc(j["kind"])} · ${esc(j["state"])} · ${esc(j["email"])}<p>Billing ID ${esc(j["customer"] ?? "none")}</p><small>Complete the provider or support action first. Closing only updates this ticket.</small>${control("resolve", j["id"].toString(), "Close ticket")}</section>',
      );
    }
    out.write('<h2>Accounts</h2>');
    for (final a in db.rows('SELECT * FROM users ORDER BY rowid DESC LIMIT 100')) {
      out.write(
        '<details><summary>${esc(a["email"])} · ${esc(a["provider"])}</summary>${control("reset", a["id"], "Revoke sessions")}${control("promo", a["id"], "Grant 30 days")}${control("revoke", a["id"], "Remove promo")}</details>',
      );
    }
    out.write('<h2>Recent operations</h2>');
    for (final a in db.rows('SELECT * FROM audit ORDER BY id DESC LIMIT 30')) {
      out.write(
        '<p>#${a["id"]} · ${esc(a["actor"])} · ${esc(a["action"])} · ${esc(a["target"])} · ${esc(a["note"])}</p>',
      );
    }
    return page('Operations', out.toString());
  }
}
