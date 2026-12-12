import 'dart:convert';
import 'package:den_hub/den_hub.dart';
import 'store.dart';

/// A deployment supplies approved documents even while enrollment is closed.
/// Only digests of random, single-use invitations belong in configuration.
class Enrollment {
  final String controller, contact, terms, notice, version;
  final Set<String> invitations;
  Enrollment(this.controller, this.contact, this.terms, this.notice, this.version, this.invitations) {
    for (final url in [terms, notice]) {
      final uri = Uri.tryParse(url);
      if (uri == null || !uri.isScheme('https') || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
        throw StateError('Provide HTTPS policy links');
      }
    }
    if (controller.trim().isEmpty ||
        !RegExp(r'^[a-zA-Z0-9._+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]+$').hasMatch(contact) ||
        !RegExp(r'^[a-zA-Z0-9._-]{1,64}$').hasMatch(version) ||
        invitations.any((v) => !RegExp(r'^[a-zA-Z0-9_-]{43}$').hasMatch(v))) {
      throw StateError('Invalid controller, privacy mailbox, version or invitation digest');
    }
  }

  factory Enrollment.fromEnvironment(Map<String, String> env) => Enrollment(
    env['DEN_CONTROLLER'] ?? '',
    env['DEN_PRIVACY_EMAIL'] ?? '',
    env['DEN_TERMS_URL'] ?? '',
    env['DEN_PRIVACY_URL'] ?? '',
    env['DEN_POLICY_VERSION'] ?? '',
    (env['DEN_PILOT_DIGESTS'] ?? '').split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet(),
  );

  String get revision =>
      pkceChallenge(base64Url.encode(utf8.encode(jsonEncode([version, controller, contact, terms, notice]))));

  String validate(Map<String, String> fields) {
    if (fields['age'] != 'adult' ||
        fields['terms'] != 'yes' ||
        fields['notice'] != 'yes' ||
        fields['revision'] != revision) {
      throw Notice(
        'Registration needs an adult, the current terms and privacy notice. Return to registration to review them.',
        403,
      );
    }
    final code = (fields['invite'] ?? '').trim();
    if (!RegExp(r'^[A-Za-z0-9_-]{32,128}$').hasMatch(code)) throw Notice('Check your pilot invitation.', 403);
    final digest = pkceChallenge(code);
    if (!invitations.contains(digest)) throw Notice('Check your pilot invitation.', 403);
    return digest;
  }
}
