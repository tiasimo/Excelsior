import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_state.dart';
import 'screens/explore_screen.dart';
import 'screens/home_screen.dart';
import 'screens/map_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/upcoming_screen.dart';
import 'theme.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  final state = AppState(prefs);
  runApp(ExcelsiorApp(state: state));
  state.load();
}

class ExcelsiorApp extends StatelessWidget {
  const ExcelsiorApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final current = state.currentTheme;
          final dark = current?.dark ?? fallbackDark;
          final light = current?.light ?? fallbackLight;
          return MaterialApp(
            title: 'Excelsior',
            debugShowCheckedModeBanner: false,
            themeMode: state.themeMode,
            theme: buildTheme(light, Brightness.light),
            darkTheme: buildTheme(dark, Brightness.dark),
            builder: (context, child) {
              final isDark = Theme.of(context).brightness == Brightness.dark;
              return Ink616(
                palette: isDark ? dark : light,
                theme: current,
                child: AtlasBackground(child: child ?? const SizedBox.shrink()),
              );
            },
            home: const Shell(),
          );
        },
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _index,
          children: const [
            HomeScreen(),
            ExploreScreen(),
            MapScreen(),
            UpcomingScreen(),
            ProfileScreen(),
          ],
        ),
      ),
      bottomNavigationBar: FloatingNav(
        index: _index,
        onTap: (i) => setState(() => _index = i),
        items: const [
          NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
          NavItem(Icons.explore_outlined, Icons.explore, 'Esplora'),
          NavItem(Icons.hub_outlined, Icons.hub, 'Mappa'),
          NavItem(Icons.event_outlined, Icons.event, 'Uscite'),
          NavItem(Icons.person_outline, Icons.person, 'Profilo'),
        ],
      ),
    );
  }
}
