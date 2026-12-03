import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend/app.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/theme/app_theme.dart';

void main() {
  Future<void> pumpApp(WidgetTester tester, ApiClient apiClient) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(FacultyTimetableApp(apiClient: apiClient));
    await tester.pumpAndSettle();
  }

  testWidgets('renders shell, theme, and navigates across all three screens', (
    WidgetTester tester,
  ) async {
    final apiClient = ApiClient(
      baseUrl: 'http://localhost:8000',
      httpClient: MockClient((request) async {
        expect(request.url.toString(), 'http://localhost:8000/api/health');
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      }),
    );

    await pumpApp(tester, apiClient);

    expect(find.text('Scheduling Problem Definition'), findsOneWidget);
    expect(find.text('API: ok'), findsOneWidget);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).theme,
      AppTheme.lightTheme,
    );

    await tester.tap(find.text('Optimize'));
    await tester.pumpAndSettle();
    expect(find.text('Algorithm Execution Workspace'), findsOneWidget);

    await tester.tap(find.text('Results'));
    await tester.pumpAndSettle();
    expect(find.text('Optimization Results'), findsOneWidget);

    await tester.tap(find.text('Problem Setup').first);
    await tester.pumpAndSettle();
    expect(find.text('Scheduling Problem Definition'), findsOneWidget);
  });

  testWidgets('survives HTTP failures and recovers on refresh', (
    WidgetTester tester,
  ) async {
    var shouldFail = true;
    final apiClient = ApiClient(
      baseUrl: 'http://localhost:8000',
      httpClient: MockClient((_) async {
        if (shouldFail) throw http.ClientException('Connection refused');
        return http.Response(jsonEncode({'status': 'ok'}), 200);
      }),
    );

    await pumpApp(tester, apiClient);
    expect(find.text('API: offline'), findsOneWidget);

    shouldFail = false;
    await tester.tap(find.byTooltip('Check backend health'));
    await tester.pumpAndSettle();
    expect(find.text('API: ok'), findsOneWidget);
  });

  test(
    'ApiClient handles non-200 responses and relative production URLs',
    () async {
      final unavailable = ApiClient(
        baseUrl: 'http://localhost:8000/',
        httpClient: MockClient((request) async {
          expect(request.url.toString(), 'http://localhost:8000/api/health');
          return http.Response('error', 503);
        }),
      );
      expect(await unavailable.checkHealth(), isFalse);

      final sameOrigin = ApiClient(
        baseUrl: '',
        httpClient: MockClient((request) async {
          expect(request.url.toString(), '/api/health');
          return http.Response('{"status":"ok"}', 200);
        }),
      );
      expect(await sameOrigin.checkHealth(), isTrue);
    },
  );
}
