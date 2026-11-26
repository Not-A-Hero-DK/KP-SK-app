import 'package:material_ui/material_ui.dart';

import 'app/conference_app.dart';
import 'features/programme/saved_activities_store_io.dart'
    if (dart.library.js_interop) 'features/programme/saved_activities_store_web.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ConferenceApp(store: createSavedActivitiesStore()));
}
