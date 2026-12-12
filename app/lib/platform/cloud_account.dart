import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// The public distribution sets this at build time. Private builds have no
/// dependency on a Den operator and never send an account or family identifier.
const cloudOrigin = String.fromEnvironment('DEN_CLOUD_ORIGIN');

bool validCloudOrigin(String value) {
  final uri = Uri.tryParse(value);
  return uri != null && uri.isScheme('https') && uri.host.isNotEmpty && uri.userInfo.isEmpty && uri.origin == value;
}

Future<void> openCloud(BuildContext context, String origin) async {
  if (!validCloudOrigin(origin)) return;
  try {
    if (await launchUrl(Uri.parse(origin), mode: LaunchMode.externalApplication, webOnlyWindowName: '_blank')) return;
  } on Object {
    // Keep the account address usable when the OS blocks a browser launch.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: SelectableText('Open $origin in your browser.')));
  }
}
