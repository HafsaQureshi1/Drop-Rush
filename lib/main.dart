import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'sound.dart';
import 'splash.dart';

export 'game.dart';
export 'menu.dart';
export 'splash.dart';
export 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
  Sfx.instance.init();
  runApp(const WhirlDropApp());
}

class WhirlDropApp extends StatelessWidget {
  const WhirlDropApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Drop Rush',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, brightness: Brightness.light),
        home: const SplashScreen(),
      );
}
