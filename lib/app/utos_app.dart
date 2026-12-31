import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../features/home/home_screen.dart';

class UtosApp extends StatelessWidget {
  const UtosApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'UTOS',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: const HomeScreen(),
    );
  }
}
