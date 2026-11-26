import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ai/ai_settings.dart';
import 'app_state.dart';
import 'home_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (font, file) in [
      ('Inter', 'Inter-OFL.txt'),
      ('JetBrains Mono', 'JetBrainsMono-OFL.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks(
          [font], await rootBundle.loadString('assets/fonts/$file'));
    }
  });
  final ai = AiSettings(persist: true);
  await ai.load();
  runApp(App(state: AppState(aiSettings: ai)));
}

class App extends StatefulWidget {
  const App({super.key, this.state});

  final AppState? state;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  late final AppState _state = widget.state ?? AppState();

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      child: MaterialApp(
        title: 'SSH Client',
        theme: buildAppTheme(),
        navigatorKey: _state.navigatorKey,
        home: const HomeScreen(),
      ),
    );
  }
}
