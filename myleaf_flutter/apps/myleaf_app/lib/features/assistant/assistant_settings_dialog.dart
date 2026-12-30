import 'package:flutter/material.dart';

import '../settings/settings_dialog.dart';

/// Opens the unified Settings dialog focused on the Assistant tab.
Future<void> showAssistantSettingsDialog(BuildContext context) {
  return showSettingsDialog(context, initialTab: 3);
}
