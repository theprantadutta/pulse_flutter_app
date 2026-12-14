@Tags(['render'])
library;

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/core/theme/pulse_theme.dart';
import 'package:pulse/data/db/app_database.dart';
import 'package:pulse/presentations/screens/ping/connection_check_sheet.dart';
import 'package:pulse/presentations/screens/ping/ping_configure.dart';
import 'package:pulse/presentations/screens/welcome/welcome_sheet.dart';
import 'package:pulse/providers/connection_check_provider.dart';
import 'package:pulse/providers/connection_provider.dart';
import 'package:pulse/providers/database_provider.dart';
import 'package:pulse/providers/ping_provider.dart';
import 'package:pulse/providers/settings_provider.dart';
import 'package:pulse/services/net/connection_check.dart';
import 'package:pulse/services/net/ping_prober.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'render_harness.dart';

/// Router fast, internet slow, or nothing past the router (per host).
class _Prober implements PingProber {
  _Prober(this.rtt);
  final Map<String, double?> rtt;

  @override
  Future<ProbeResult> probe(
    String host, {
    Duration timeout = const Duration(seconds: 2),
    int packetSize = 56,
    int ttl = 64,
    ProbeFamily family = ProbeFamily.auto,
  }) async {
    final ms = rtt[host];
    return ms == null
        ? const ProbeResult(status: ProbeStatus.timeout)
        : ProbeResult(status: ProbeStatus.ok, rttMs: ms, from: host);
  }
}

/// The connection check, the welcome sheet (onboarding, Dec 2026).
void main() {
  setUpAll(loadPulseFonts);

  Future<ProviderContainer> seed(Map<String, double?> rtt) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    return ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(AppDatabase(NativeDatabase.memory())),
        pingProberProvider.overrideWithValue(_Prober(rtt)),
        gatewayProvider.overrideWith((ref) async => '192.168.0.1'),
        connectionProvider.overrideWith((ref) => const Stream.empty()),
        dnsCheckProvider.overrideWithValue(() async => true),
      ],
    );
  }

  /// A sheet's content on a plain page, as it looks once the sheet is up.
  Widget sheet(ProviderContainer c, Widget child, Brightness b) => pulseTestApp(
    c,
    Builder(
      builder: (context) => Scaffold(
        backgroundColor: context.colors.surfaceContainerLow,
        body: SafeArea(child: child),
      ),
    ),
    brightness: b,
  );

  for (final (name, rtt, verdict) in [
    ('good', {'192.168.0.1': 3.0, '1.1.1.1': 21.0, '8.8.8.8': 28.0}, CheckVerdict.good),
    ('internet_down', {'192.168.0.1': 4.0, '1.1.1.1': null, '8.8.8.8': null}, CheckVerdict.internetDown),
  ]) {
    testWidgets('connection check: $name', (tester) async {
      final c = (await tester.runAsync(() => seed(rtt)))!;
      await tester.runAsync(() async {
        c.listen(connectionCheckProvider, (_, _) {});
        await c.read(connectionCheckProvider.notifier).run();
      });
      expect(c.read(connectionCheckProvider).result!.verdict, verdict);
      for (final b in Brightness.values) {
        await renderToPng(
          tester,
          'check_${name}_phone_${b.name}',
          sheet(c, const ConnectionCheckSheet(), b),
          size: kPhone,
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async => c.dispose());
    });
  }

  testWidgets('welcome sheet', (tester) async {
    final c = (await tester.runAsync(() => seed(const {})))!;
    for (final b in Brightness.values) {
      await renderToPng(tester, 'welcome_phone_${b.name}', sheet(c, const WelcomeSheet(), b), size: kPhone);
      expect(find.text('Is my internet OK?'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async => c.dispose());
  });
}
