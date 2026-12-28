import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/app_toast.dart';

/// Opens external URLs in the system browser/app with a safe clipboard fallback
/// for headless environments or devices without a matching handler.
class ExternalUrlLauncher {
  const ExternalUrlLauncher._();

  static Future<void> openOrCopy(
    BuildContext context,
    String url, {
    String? label,
  }) async {
    final uri = Uri.tryParse(url);
    var opened = false;
    if (uri != null) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } on MissingPluginException {
        opened = false;
      } on PlatformException {
        opened = false;
      } catch (_) {
        opened = false;
      }
    }

    if (opened || !context.mounted) return;

    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    AppToast.show(
      context,
      message: label != null ? 'Copied $label link' : 'Copied link: $url',
    );
  }
}
