import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'http_util.dart';

/// Only explicitly managed hosts consult a loopback account service. The
/// tenant's configured origin is authoritative, never a caller-supplied Host.
class Managed {
  /// Self-host installations have no account dependency.
  static bool get active => Platform.environment['DEN_MANAGED'] == '1';

  /// Premium HTTP surfaces. Ending an existing share always stays possible.
  static bool gated(Iterable<String> parts) {
    final path = parts.where((p) => p.isNotEmpty).join('/');
    return path == 'mcp' ||
        RegExp(r'^api/v1/(actions|members|today|events|chores|lists|items|points|history|search|stream)(/|$)').hasMatch(path) ||
        (path.startsWith('api/v1/families/') && !path.endsWith('/end'));
  }

  /// A model credit is spent after the hub verifies the actor, policy and request.
  static Future<void> check(Uri? base, {bool model = false}) async {
    if (!active) return;
    final token = Platform.environment['DEN_CLOUD_TOKEN'] ?? '';
    final port = int.tryParse(Platform.environment['DEN_CLOUD_PORT'] ?? '9411');
    if (base == null || token.length < 32 || port == null) throw ApiError(503, 'cloud_offline', 'Account service unavailable.');
    try {
      final req = http.Request('POST', Uri.parse('http://127.0.0.1:$port/internal/permit'))
        ..followRedirects = false
        ..headers['authorization'] = 'Bearer $token'
        ..bodyFields = {'url': base.origin, 'action': model ? 'model' : 'access'};
      final res = await http.Response.fromStream(
        await req.send().timeout(const Duration(seconds: 4)),
      ).timeout(const Duration(seconds: 4));
      if (res.statusCode == 402) {
        throw ApiError(
          402,
          'plan_required',
          model ? 'Check your Plus plan and remaining AI credits.' : 'This feature needs Den Plus.',
        );
      }
      if (res.statusCode != 200 || res.body != 'ok') throw const FormatException();
    } on ApiError {
      rethrow;
    } on Object {
      throw ApiError(503, 'cloud_offline', 'Account service unavailable.');
    }
  }

  /// Sends only a validated, approval-required invitation. Never send a
  /// preapproved device credential or accept message text from a caller.
  static Future<void> mail(Uri link, String recipient, String slot) async {
    final key = Platform.environment['RESEND_API_KEY'], from = Platform.environment['DEN_INVITE_FROM'];
    if (!active || key == null || from == null) {
      throw ApiError(503, 'mail_offline', 'Email is unavailable. Share the link instead.');
    }
    try {
      final request = http.Request('POST', Uri.https('api.resend.com', '/emails'))
        ..followRedirects = false
        ..headers.addAll({'authorization': 'Bearer $key', 'content-type': 'application/json', 'idempotency-key': 'invite-$slot'})
        ..body = jsonEncode({
          'from': from,
          'to': [recipient],
          'subject': 'You’re invited to a family on Den',
          'text':
              'Open this private invitation on the device you want to use. A parent will approve it.\n\n$link\n\nIf you weren’t expecting this, ignore this email.',
        });
      final response = await http.Response.fromStream(
        await request.send().timeout(const Duration(seconds: 10)),
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) throw const FormatException();
    } on Object {
      throw ApiError(503, 'mail_failed', 'Email was not confirmed. Share the link instead.');
    }
  }
}
