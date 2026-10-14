import 'package:flutter/material.dart';

import 'connect_screen.dart';

void main() => runApp(const App());

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SSH Client',
      theme: ThemeData.dark(useMaterial3: true),
      home: const ConnectScreen(),
    );
  }
}
