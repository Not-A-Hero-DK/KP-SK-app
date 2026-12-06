import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/conference_app.dart';
import 'features/backend/create_conference_api.dart'
    if (dart.library.io) 'features/backend/create_conference_api_io.dart'
    if (dart.library.js_interop) 'features/backend/create_conference_api_web.dart';
import 'features/contacts/saved_contacts_io.dart'
    if (dart.library.js_interop) 'features/contacts/saved_contacts_web.dart';
import 'features/settings/preferences_io.dart'
    if (dart.library.js_interop) 'features/settings/preferences_web.dart';
import 'features/programme/saved_activities_store_io.dart'
    if (dart.library.js_interop) 'features/programme/saved_activities_store_web.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (name, filename) in const [
      ('Lato', 'Lato'),
      ('Crimson Pro', 'CrimsonPro'),
      ('Source Code Pro', 'SourceCodePro'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/fonts/OFL-$filename.txt'));
    }
  });
  runApp(
    ConferenceApp(
      store: createSavedActivitiesStore(),
      backendLoader: createConferenceApi,
      preferencesStore: createAppPreferencesStore(),
      contactsStore: createSavedContactsStore(),
    ),
  );
}
