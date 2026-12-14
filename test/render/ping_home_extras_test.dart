@Tags(['render'])
library;

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/data/db/app_database.dart';
import 'package:pulse/data/models/ping_models.dart';
import 'package:pulse/presentations/screens/ping/ping_configure.dart';
import 'package:pulse/presentations/screens/ping/ping_screen.dart';
import 'package:pulse/presentations/screens/ping/ping_suggestions.dart';
import 'package:pulse/providers/connection_provider.dart';
import 'package:pulse/providers/database_provider.dart';
import 'package:pulse/providers/ping_provider.dart';
import 'package:pulse/providers/settings_provider.dart';
import 'package:pulse/services/net/ping_prober.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'render_harness.dart';

class _Prober implements PingProber {
  @override
  Future<ProbeResult> probe(
    String host, {
    Duration timeout = const Duration(seconds: 2),
    int packetSize = 56,
    int ttl = 64,
    ProbeFamily family = ProbeFamily.auto,
  }) async => ProbeResult(status: ProbeStatus.ok, rttMs: 31.4, ttl: 117, from: host);
}

/// Ping home's "More tools" row and the "Watch this host" card (Dec 2026).
void main() {
  setUpAll(loadPulseFonts);

  Future<ProviderContainer> seed() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    return ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(AppDatabase(NativeDatabase.memory())),
        pingProberProvider.overrideWithValue(_Prober()),
        gatewayProvider.overrideWith((ref) async => '192.168.0.1'),
        connectionProvider.overrideWith((ref) => const Stream.empty()),
      ],
    );
  }

  Future<void> scrollToEnd(WidgetTester tester) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -2000));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a host pinged before offers Watch, and the tools row is under it', (tester) async {
    final c = (await tester.runAsync(seed))!;
    final board = c.read(pingBoardProvider.notifier);
    await tester.runAsync(() async {
      await c.read(gatewayProvider.future);
      // A finished run in History, then the same host pinged again.
      final id = await board.start('8.8.8.8', name: 'Google DNS', params: const PingParams(intervalMs: 100));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await board.stop(id!);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      // Listen (not read(.future)): the db streams never close.
      c
        ..listen(pingedBeforeProvider('8.8.8.8'), (_, _) {})
        ..listen(monitoredProvider('8.8.8.8'), (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });

    for (final b in Brightness.values) {
      await renderToPng(
        tester,
        'ping_home_watch_phone_${b.name}',
        pulseTestApp(c, const PingScreen(), brightness: b),
        size: kPhone,
      );
      expect(find.text('Watch Google DNS?'), findsOneWidget);
      await renderToPng(
        tester,
        'ping_home_tools_phone_${b.name}',
        pulseTestApp(c, const PingScreen(), brightness: b),
        size: kPhone,
        before: () => scrollToEnd(tester),
      );
      expect(find.text('More tools'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    // "Not now" hides it for good.
    c.read(watchHintDismissedProvider.notifier).dismiss('8.8.8.8');
    await tester.pumpWidget(pulseTestApp(c, const PingScreen()));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Watch Google DNS?'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await board.stopAll();
      c.dispose();
    });
  });

  testWidgets('the empty Ping screen shows the tools row', (tester) async {
    final c = (await tester.runAsync(seed))!;
    await tester.runAsync(() async {
      c.listen(recentTargetsProvider, (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await renderToPng(
      tester,
      'ping_home_empty_tools_phone_dark',
      pulseTestApp(c, const PingScreen()),
      size: kPhone,
      before: () => tester.pump(const Duration(milliseconds: 500)),
    );
    expect(find.text('More tools'), findsOneWidget);
    expect(find.text('Router'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async => c.dispose());
  });
}
