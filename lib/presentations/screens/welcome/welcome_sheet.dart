import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/pulse/pulse.dart';
import '../../../providers/database_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/usage_counts.dart';
import '../../navigation/destinations.dart';
import '../ping/connection_check_sheet.dart';

const kWelcomeShownKey = 'pulse.welcome.shown';

/// Shows the one-time welcome on a brand-new install: "What do you want to do
/// first?" with four answers that open the right tool. Not a walkthrough; one
/// tap and the person is using Pulse. People who already have History (an
/// update from an older version) never see it.
Future<void> maybeShowWelcome(BuildContext context, WidgetRef ref) async {
  if (Platform.environment.containsKey('FLUTTER_TEST')) return;
  final prefs = ref.read(sharedPreferencesProvider);
  if (prefs.getBool(kWelcomeShownKey) ?? false) return;
  await prefs.setBool(kWelcomeShownKey, true);
  final db = ref.read(databaseProvider);
  final used = await (db.select(db.sessions)..limit(1)).get();
  if (used.isNotEmpty || !context.mounted) return;
  final pick = await showModalBottomSheet<_Pick>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const WelcomeSheet(),
  );
  if (!context.mounted) return;
  UsageCounts.count(switch (pick) {
    _Pick.check => UsageEvent.welcomeCheck,
    _Pick.speed => UsageEvent.welcomeSpeed,
    _Pick.lan => UsageEvent.welcomeLan,
    _Pick.router => UsageEvent.welcomeRouter,
    null => UsageEvent.welcomeSkip,
  });
  switch (pick) {
    case _Pick.check:
      await showConnectionCheck(context, ref);
    case _Pick.speed:
      context.push(Routes.speed);
    case _Pick.lan:
      context.push(Routes.lan);
    case _Pick.router:
      context.push(Routes.router);
    case null:
      break;
  }
}

enum _Pick { check, speed, lan, router }

class WelcomeSheet extends StatelessWidget {
  const WelcomeSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget option(_Pick pick, String title, String subtitle, PulseShape shape, PulseTone tone, PulseIcons icon) =>
        PulseListItem(
          title: title,
          subtitle: subtitle,
          minHeight: 72,
          leading: PulseShapeBadge(shape: shape, tone: tone, icon: icon, size: 44),
          trailing: const PulseIcon(PulseIcons.chevR, size: 20),
          onTap: () => Navigator.of(context).pop(pick),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: PulseLogo(size: 64)),
          const SizedBox(height: 14),
          Semantics(
            header: true,
            child: Text('Welcome to Pulse', textAlign: TextAlign.center, style: context.type.headlineSmall),
          ),
          const SizedBox(height: 6),
          Text(
            'Network tools that tell you what is going on. No account, no tracking.\nWhat do you want to do first?',
            textAlign: TextAlign.center,
            style: context.type.bodyMedium!.copyWith(color: c.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          PulseSegmentedList(
            animate: false,
            children: [
              option(
                _Pick.check,
                'Is my internet OK?',
                'One tap checks your Wi-Fi, router and internet',
                PulseShape.cookie9,
                PulseTone.pink,
                PulseIcons.signal,
              ),
              option(
                _Pick.speed,
                'How fast is my internet?',
                'Download, upload and latency',
                PulseShape.sunny,
                PulseTone.pink,
                PulseIcons.gauge,
              ),
              option(
                _Pick.lan,
                "Who's on my Wi-Fi?",
                'Every device on your network',
                PulseShape.pill,
                PulseTone.lime,
                PulseIcons.lan,
              ),
              option(
                _Pick.router,
                'Manage my router',
                'Devices, Wi-Fi, guest network, restart',
                PulseShape.cookie7,
                PulseTone.lime,
                PulseIcons.router,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(
            child: TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text("I'll look around")),
          ),
        ],
      ),
    );
  }
}
