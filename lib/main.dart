import 'package:material_ui/material_ui.dart';

import 'app/utos_app.dart';
import 'services/button_sound_service.dart';
import 'services/haptic_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await ButtonSoundService.instance.init();
  await HapticService.instance.init();
  runApp(const UtosApp());
}
