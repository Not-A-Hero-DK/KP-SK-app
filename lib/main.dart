import 'package:material_ui/material_ui.dart';

import 'app/conference_app.dart';
import 'features/programme/programme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ConferenceApp(store: FileSavedActivitiesStore()));
}
