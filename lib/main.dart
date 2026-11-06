import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/boot.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Splash animasi tampil langsung; database & data contoh disiapkan di BootApp.
  runApp(const BootApp());
}
