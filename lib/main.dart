import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Set initial orientation to portrait only
  SystemChrome.setPreferredOrientations(const <DeviceOrientation>[
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);
  runApp(const BluetoothControllerApp());
}

class BluetoothControllerApp extends StatelessWidget {
  const BluetoothControllerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Bluetooth Controller',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF030303),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFE5E5E5),
          secondary: Color(0xFF9F9F9F),
          surface: Color(0xFF121212),
        ),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
