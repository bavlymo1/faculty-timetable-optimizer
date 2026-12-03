import 'package:flutter/material.dart';

import 'core/network/api_client.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/app_shell.dart';

class FacultyTimetableApp extends StatelessWidget {
  const FacultyTimetableApp({super.key, this.apiClient});

  final ApiClient? apiClient;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Faculty Timetable Optimizer',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: AppShell(apiClient: apiClient),
    );
  }
}
