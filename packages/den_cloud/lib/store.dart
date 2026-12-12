import 'enrollment.dart';
import 'package:den_hub/den_hub.dart';
import 'package:sqlite3/sqlite3.dart';

typedef RecordMap = Map<String, Object?>;

class Notice implements Exception {
  Notice(this.message, [this.status = 400]);
  final String message;
  final int status;
}

class Store {
  final Database db;
  final int Function() clock;
  Store(this.db, this.clock) {
    db.execute('''
    PRAGMA foreign_keys=ON;
    PRAGMA busy_timeout=5000;
    PRAGMA journal_mode=WAL;
    CREATE TABLE IF NOT EXISTS users(
      id TEXT PRIMARY KEY, provider TEXT NOT NULL, subject TEXT NOT NULL, email TEXT NOT NULL,
      customer TEXT UNIQUE, paid INTEGER DEFAULT 0, promo INTEGER DEFAULT 0,
      enabled INTEGER DEFAULT 1, UNIQUE(provider,subject));
    CREATE TABLE IF NOT EXISTS sessions(
      digest TEXT PRIMARY KEY, owner TEXT REFERENCES users, expires INTEGER NOT NULL, csrf TEXT NOT NULL);
    CREATE TABLE IF NOT EXISTS flows(
      state TEXT PRIMARY KEY, browser TEXT, provider TEXT, nonce TEXT, verifier TEXT, expires INTEGER);
    CREATE TABLE IF NOT EXISTS billing_attempts(owner TEXT PRIMARY KEY REFERENCES users);
    CREATE TABLE IF NOT EXISTS registrations(
      state TEXT PRIMARY KEY REFERENCES flows ON DELETE CASCADE, digest TEXT NOT NULL,
      revision TEXT NOT NULL, accepted INTEGER NOT NULL);
    CREATE TABLE IF NOT EXISTS spent(digest TEXT PRIMARY KEY);
    CREATE TABLE IF NOT EXISTS receipts(
      owner TEXT PRIMARY KEY REFERENCES users, version TEXT NOT NULL, terms TEXT NOT NULL,
      notice TEXT NOT NULL, accepted INTEGER NOT NULL);
    CREATE INDEX IF NOT EXISTS flows_expiry ON flows(expires);
    CREATE INDEX IF NOT EXISTS sessions_expiry ON sessions(expires);
    CREATE TABLE IF NOT EXISTS nodes(
      name TEXT PRIMARY KEY, capacity INTEGER NOT NULL, accepting INTEGER DEFAULT 1);
    CREATE TABLE IF NOT EXISTS homes(
      url TEXT PRIMARY KEY, owner TEXT REFERENCES users, node TEXT REFERENCES nodes,
      label TEXT, request TEXT, device TEXT, UNIQUE(owner,request));
    CREATE TABLE IF NOT EXISTS credits(
      owner TEXT REFERENCES users, month TEXT, used INTEGER DEFAULT 0, PRIMARY KEY(owner,month));
    CREATE TABLE IF NOT EXISTS audit(
      id INTEGER PRIMARY KEY, at INTEGER, actor TEXT, action TEXT, target TEXT, note TEXT);
    CREATE TABLE IF NOT EXISTS jobs(
      id INTEGER PRIMARY KEY, owner TEXT REFERENCES users, kind TEXT, state TEXT DEFAULT 'open',
      opened INTEGER, UNIQUE(owner,kind,state) ON CONFLICT IGNORE);
    ''');
  }
  int get now => clock();
  List<Row> rows(String sql, [List<Object?> args = const []]) => db.select(sql, args).toList();
  Row? one(String sql, [List<Object?> args = const []]) => rows(sql, args).firstOrNull;
  void run(String sql, [List<Object?> args = const []]) => db.execute(sql, args);
  T transaction<T>(T Function() action) {
    run('BEGIN IMMEDIATE');
    try {
      final value = action();
      run('COMMIT');
      return value;
    } catch (_) {
      run('ROLLBACK');
      rethrow;
    }
  }

  void audit(String actor, String action, String target, [String reason = '']) =>
      run('INSERT INTO audit(at,actor,action,target,note) VALUES(?,?,?,?,?)', [now, actor, action, target, reason]);
  void prune() => transaction(() {
    run('DELETE FROM sessions WHERE expires<=?', [now]);
    run('DELETE FROM flows WHERE expires<=?', [now]);
    run('DELETE FROM credits WHERE month<?', [month]);
  });

  /// Called only after OIDC verification. A returning sign-in cannot create a user.
  String login(OidcIdentity identity, {RecordMap? registration, Enrollment? policy}) => transaction(() {
    final existing = one('SELECT * FROM users WHERE provider=? AND subject=?', [identity.provider, identity.sub]);
    final owner = existing?['id'] ?? randomToken(16);
    if (existing == null) {
      if (registration == null ||
          policy == null ||
          registration['revision'] != policy.revision ||
          !policy.invitations.contains(registration['digest']) ||
          (registration['accepted'] as int) + 600000 <= now) {
        throw Notice('No account found. Use the same sign-in as before or register with a pilot invitation.', 403);
      }
      run('INSERT OR IGNORE INTO spent VALUES(?)', [registration['digest']]);
      if (db.updatedRows != 1) throw Notice('This pilot invitation has already been used.', 403);
      run('INSERT INTO users(id,provider,subject,email) VALUES(?,?,?,?)', [
        owner,
        identity.provider,
        identity.sub,
        identity.email,
      ]);
      run('INSERT INTO receipts VALUES(?,?,?,?,?)', [
        owner,
        policy.version,
        policy.terms,
        policy.notice,
        registration['accepted'],
      ]);
    } else {
      if (existing['enabled'] != 1) throw Notice('Account paused. Contact support.', 403);
      run('UPDATE users SET email=? WHERE id=?', [identity.email, owner]);
    }
    final token = randomToken();
    run('INSERT INTO sessions VALUES(?,?,?,?)', [pkceChallenge(token), owner, now + 86400000, randomToken()]);
    return token;
  });

  Map<String, Object?> exportAccount(String id) => {
    'schema': 'den-account-v1',
    'generated_ms': now,
    'account': one('SELECT id,provider,subject,email,customer,paid,promo,enabled FROM users WHERE id=?', [id]),
    'registration': one('SELECT version,terms,notice,accepted FROM receipts WHERE owner=?', [id]),
    'shortcuts': rows('SELECT url,label FROM homes WHERE owner=?', [id]),
    'ai_usage': rows('SELECT month,used FROM credits WHERE owner=?', [id]),
    'requests': rows('SELECT id,kind,state,opened FROM jobs WHERE owner=?', [id]),
  };

  bool canErase(String id) =>
      one(
        '''SELECT id FROM users WHERE id=? AND customer IS NULL AND paid=0
    AND NOT EXISTS(SELECT 1 FROM homes WHERE owner=users.id)
    AND NOT EXISTS(SELECT 1 FROM billing_attempts WHERE owner=users.id)
    AND NOT EXISTS(SELECT 1 FROM jobs WHERE owner=users.id)
    AND NOT EXISTS(SELECT 1 FROM audit WHERE actor=users.id)''',
        [id],
      ) !=
      null;

  void eraseUnused(String id, String token) => transaction(() {
    final current = session(token);
    if (current?['id'] != id || (current!['expires'] as int) - 86400000 + 300000 <= now) {
      throw Notice('Sign out and sign back in before deleting your account.', 403);
    }
    if (!canErase(id)) throw Notice('Use the deletion request so support can check linked records.');
    for (final table in ['receipts', 'credits', 'sessions']) {
      run('DELETE FROM $table WHERE owner=?', [id]);
    }
    run("UPDATE audit SET target='removed' WHERE target=?", [id]);
    run('DELETE FROM users WHERE id=?', [id]);
  });
  Row? session(String token) => one(
    '''SELECT u.*,s.csrf,s.expires FROM users u JOIN sessions s ON u.id=s.owner
      WHERE digest=? AND expires>? AND enabled=1''',
    [pkceChallenge(token), now],
  );
  bool plus(RecordMap u) => u['enabled'] == 1 && ((u['paid'] as int) > now || (u['promo'] as int) > now);
  String get month => DateTime.fromMillisecondsSinceEpoch(now, isUtc: true).toIso8601String().substring(0, 7);
  int used(String owner) =>
      one('SELECT used FROM credits WHERE owner=? AND month=?', [owner, month])?['used'] as int? ?? 0;
  void permit(String url, bool debit, int allowance) => transaction(() {
    final user = one('SELECT u.* FROM users u JOIN homes h ON u.id=h.owner WHERE h.url=?', [url]);
    if (user == null || !plus(user)) throw Notice('Den Plus is required.', 402);
    if (!debit) return;
    final owner = user['id'] as String;
    if (used(owner) >= allowance) throw Notice('No more AI credits this month.', 402);
    run('INSERT INTO credits VALUES(?,?,1) ON CONFLICT(owner,month) DO UPDATE SET used=used+1', [owner, month]);
  });
  List<Row> nodes() => rows('''SELECT n.*,count(h.url) AS filled FROM nodes n LEFT JOIN homes h ON n.name=h.node
      GROUP BY n.name ORDER BY count(h.url)*1.0/n.capacity,n.name''');
  Row reserve(String owner, String label, String request, Set<String> online) => transaction(() {
    final retry = one('SELECT * FROM homes WHERE owner=? AND request=?', [owner, request]);
    if (retry != null) return retry;
    final user = one('SELECT * FROM users WHERE id=? AND enabled=1', [owner]);
    if (user == null) throw Notice('Sign in again.', 403);
    if (label.trim().isEmpty || label.length > 60 || request.isEmpty || request.length > 80) {
      throw Notice('Choose a family name.');
    }
    final count = rows('SELECT url FROM homes WHERE owner=?', [owner]).length;
    if (count >= (plus(user) ? 5 : 1)) throw Notice('Your plan has no more family spaces.', 402);
    final node = nodes()
        .where((n) => online.contains(n['name']) && n['accepting'] == 1 && n['filled'] < n['capacity'])
        .firstOrNull;
    if (node == null) throw Notice('We need more room. Please try again shortly.', 503);
    final url = 'https://f-${randomToken(16).toLowerCase().replaceAll("_", "x")}-home.${node["name"]}';
    run('INSERT INTO homes(url,owner,node,label,request) VALUES(?,?,?,?,?)', [
      url,
      owner,
      node['name'],
      label.trim(),
      request,
    ]);
    audit(owner, 'reserve', url);
    return one('SELECT * FROM homes WHERE url=?', [url])!;
  });
  void operate(String actor, String command, String target, String reason) => transaction(() {
    if (reason.trim().length < 4 || reason.length > 200) throw Notice('Provide a short reason for the audit log.');
    if (command == 'drain' || command == 'resume') {
      run('UPDATE nodes SET accepting=? WHERE name=?', [command == 'resume' ? 1 : 0, target]);
    } else if (command == 'resolve') {
      run("UPDATE jobs SET state='closed-'||id WHERE id=? AND state NOT LIKE 'closed-%'", [target]);
    } else {
      if (target == actor) throw Notice('Another operator must do this.');
      switch (command) {
        case 'reset':
          run('DELETE FROM sessions WHERE owner=?', [target]);
        case 'promo':
          run('UPDATE users SET promo=? WHERE id=?', [now + 30 * 86400000, target]);
        case 'revoke':
          run('UPDATE users SET promo=0 WHERE id=?', [target]);
        default:
          throw Notice('Unknown command.');
      }
    }
    if (db.updatedRows == 0) throw Notice('Nothing changed.');
    audit(actor, command, target, reason);
  });
}
