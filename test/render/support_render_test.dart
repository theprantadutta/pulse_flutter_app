@Tags(['render'])
library;

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/data/db/app_database.dart';
import 'package:pulse/presentations/navigation/destinations.dart';
import 'package:pulse/presentations/screens/settings/support_screen.dart';
import 'package:pulse/providers/database_provider.dart';
import 'package:pulse/providers/settings_provider.dart';
import 'package:pulse/services/store/tip_jar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'render_harness.dart';

/// A tip jar frozen in one state (no store in tests).
class _Jar extends TipJar {
  _Jar(this.fixed);
  final TipJarState fixed;

  @override
  TipJarState build() => fixed;

  @override
  Future<void> load() async {}
}

const _prices = {Tip.small: r'$0.99', Tip.medium: r'$2.99', Tip.large: r'$9.99'};

/// Settings › Support us: first visit, a supporter, right after a tip, the
/// store unreachable, and desktop.
void main() {
  setUpAll(loadPulseFonts);

  final cases = <String, (bool, TipJarState)>{
    'new': (true, const TipJarState(status: TipJarStatus.ready, prices: _prices)),
    'supporter': (true, const TipJarState(status: TipJarStatus.ready, prices: _prices, thanked: 3)),
    'thanked': (true, const TipJarState(status: TipJarStatus.ready, prices: _prices, thanked: 1, justThanked: true)),
    'offline': (true, const TipJarState(status: TipJarStatus.unavailable)),
    'desktop': (false, const TipJarState(status: TipJarStatus.unavailable)),
  };

  for (final MapEntry(key: name, value: (mobile, state)) in cases.entries) {
    testWidgets('support: $name', (tester) async {
      final c = (await tester.runAsync(() async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        return ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            databaseProvider.overrideWithValue(AppDatabase(NativeDatabase.memory())),
            tipJarSupportedProvider.overrideWithValue(mobile),
            tipJarProvider.overrideWith(() => _Jar(state)),
          ],
        );
      }))!;
      final failures = await renderMatrix(
        tester,
        'support_$name',
        c,
        const SupportScreen(),
        location: Routes.support,
        devices: name == 'new' ? const {'phone': kPhone, 'tablet': kTablet} : const {'phone': kPhone},
      );
      expect(failures, isEmpty);
      if (mobile && state.status == TipJarStatus.ready) {
        expect(find.text(r'$2.99'), findsOneWidget);
        if (name == 'new') expect(find.text('Good to know'), findsOneWidget);
      }
      if (state.thanked > 0) expect(find.textContaining('Supporter'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async => c.dispose());
    });
  }
}
