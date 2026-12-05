import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

/// An email app the parent can jump to from "Check your email".
class EmailApp {
  final String name;
  final Uri uri;

  const EmailApp(this.name, this.uri);
}

/// The ones we look for. Each scheme must also be listed under
/// LSApplicationQueriesSchemes in ios/Runner/Info.plist, or iOS always
/// says it can't open it.
final knownEmailApps = [
  EmailApp('Mail', Uri.parse('message://')),
  EmailApp('Gmail', Uri.parse('googlegmail://')),
  EmailApp('Outlook', Uri.parse('ms-outlook://')),
  EmailApp('Yahoo Mail', Uri.parse('ymail://')),
];

/// The email apps installed on this phone, in [knownEmailApps] order.
/// iOS only: Android has no link that opens an inbox, so the button is
/// left off there. Empty on the simulator, which has no Mail app.
final installedEmailAppsProvider = FutureProvider<List<EmailApp>>((_) async {
  if (defaultTargetPlatform != TargetPlatform.iOS) return const [];
  final installed = <EmailApp>[];
  for (final app in knownEmailApps) {
    try {
      if (await canLaunchUrl(app.uri)) installed.add(app);
    } catch (_) {}
  }
  return installed;
});

Future<void> openEmailApp(EmailApp app) async {
  try {
    await launchUrl(app.uri, mode: LaunchMode.externalApplication);
  } catch (_) {}
}
