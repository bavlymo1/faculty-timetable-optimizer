import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:frontend/app.dart';
import 'package:frontend/core/network/api_client.dart';
import 'package:frontend/core/theme/app_theme.dart';
import 'package:frontend/core/widgets/app_sidebar.dart';
import 'package:frontend/features/optimization/presentation/optimization_screen.dart';
import 'package:frontend/features/problem_setup/presentation/problem_setup_screen.dart';
import 'package:frontend/features/results/presentation/results_screen.dart';

void main() {
  Future<void> pumpApp(
    WidgetTester tester,
    ApiClient apiClient, {
    Size size = const Size(1440, 900),
  }) async {
    tester.view.physicalSize = size;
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

  testWidgets('fills the available workspace on a wide browser', (
    WidgetTester tester,
  ) async {
    const viewport = Size(1920, 1080);
    final apiClient = ApiClient(
      baseUrl: 'http://localhost:8000',
      httpClient: MockClient(
        (_) async => http.Response(jsonEncode({'status': 'ok'}), 200),
      ),
    );
    await pumpApp(tester, apiClient, size: viewport);

    final sidebar = tester.getRect(find.byType(AppSidebar));
    void expectFullWorkspace(Finder screen) {
      final rect = tester.getRect(screen);
      expect(rect.left, sidebar.right + 16);
      expect(rect.right, viewport.width - 16);
      expect(rect.bottom, greaterThanOrEqualTo(viewport.height - 16));
    }

    expectFullWorkspace(find.byType(ProblemSetupScreen));
    final continueButton = tester.getRect(
      find.widgetWithText(FilledButton, 'Continue to Optimization'),
    );
    expect(continueButton.bottom, greaterThan(viewport.height - 64));

    await tester.tap(find.text('Optimize'));
    await tester.pumpAndSettle();
    expectFullWorkspace(find.byType(OptimizationScreen));

    await tester.tap(find.text('Results'));
    await tester.pumpAndSettle();
    expectFullWorkspace(find.byType(ResultsScreen));
    expect(tester.takeException(), isNull);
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

  for (final viewport in const <Size>[
    Size(1366, 768),
    Size(1280, 720),
    Size(1024, 768),
    Size(853, 480),
    Size(683, 512),
  ]) {
    testWidgets(
      'navigates cleanly without overflow at ${viewport.width.toInt()}x${viewport.height.toInt()}',
      (WidgetTester tester) async {
        final apiClient = ApiClient(
          baseUrl: 'http://localhost:8000',
          httpClient: MockClient(
            (_) async => http.Response(jsonEncode({'status': 'ok'}), 200),
          ),
        );

        await pumpApp(tester, apiClient, size: viewport);
        expect(tester.takeException(), isNull);
        expect(find.text('Scheduling Problem Definition'), findsOneWidget);

        await tester.tap(find.text('Optimize').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Algorithm Execution Workspace'), findsOneWidget);

        await tester.tap(find.text('Results').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Optimization Results'), findsOneWidget);

        if (viewport.width == 683) {
          final resultsChip = tester.widget<ChoiceChip>(
            find.widgetWithText(ChoiceChip, 'Results'),
          );
          expect(resultsChip.selected, isTrue);
          expect(resultsChip.showCheckmark, isFalse);
        }
      },
    );
  }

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
