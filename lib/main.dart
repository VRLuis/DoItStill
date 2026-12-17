import 'package:desktop_multi_window/desktop_multi_window.dart';
import 'package:flutter/material.dart';

import 'app/do_right_now_app.dart';
import 'features/desktop_integrations/mini_player_window.dart';
import 'features/desktop_integrations/mini_player_window_configuration.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String arguments = '';
  try {
    arguments = (await WindowController.fromCurrentEngine()).arguments;
  } on Object {
    // The main application remains usable if multi-window support is missing.
  }
  final configuration = MiniPlayerWindowConfiguration.tryParse(arguments);
  if (configuration != null) {
    runApp(MiniPlayerWindow(configuration: configuration));
    return;
  }
  runApp(const DoRightNowApp());
}
