import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final interLicense = await rootBundle.loadString(
      'assets/fonts/Inter-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(<String>['Inter'], interLicense);

    final jetBrainsMonoLicense = await rootBundle.loadString(
      'assets/fonts/JetBrainsMono-OFL.txt',
    );
    yield LicenseEntryWithLineBreaks(<String>[
      'JetBrains Mono',
    ], jetBrainsMonoLicense);
  });

  runApp(const FacultyTimetableApp());
}
