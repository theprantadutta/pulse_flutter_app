import 'package:drift/drift.dart' hide Column;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/pulse/pulse.dart';
import '../../../data/models/session_tool.dart';
import '../../../providers/database_provider.dart';
import '../../../providers/ping_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../../services/usage_counts.dart';
import '../../navigation/tools_catalog.dart';
import '../monitor/monitor_sheets.dart';
import 'connection_check_sheet.dart';

// Ping is the first screen and most people never leave it (Dec 2026 usage
// counts: 325 pings against single digits for every other tool). These put the
// other tools, and Monitor, where people already are.

// ---------------------------------------------------------------------------
// More tools
// ---------------------------------------------------------------------------

/// The tools on Ping home, Router first (it's what sets Pulse apart).
final kHomeTools = [
  kRouterTool,
  ...[
    for (final t in kTools)
      if (t != kPingTool && t != kRouterTool) t,
  ],
];

/// "More tools": a row of tool tiles under the Ping home content.
class PingToolsRow extends StatelessWidget {
  const PingToolsRow({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PulseSectionLabel('More tools', padding: EdgeInsets.fromLTRB(4, 18, 0, 8)),
        SizedBox(
          height: 108,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: kHomeTools.length + 1,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, i) => i == 0 ? const _CheckTile() : _ToolTile(tool: kHomeTools[i - 1]),
          ),
        ),
      ],
    );
  }
}

/// "Check" opens the connection check (not a tool route).
class _CheckTile extends ConsumerWidget {
  const _CheckTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Tile(
    name: 'Check',
    semantics: 'Check my connection',
    badge: const PulseShapeBadge(shape: PulseShape.cookie9, tone: PulseTone.pink, icon: PulseIcons.signal, size: 48),
    onTap: () => showConnectionCheck(context, ref),
  );
}

class _ToolTile extends StatelessWidget {
  const _ToolTile({required this.tool});
  final PulseTool tool;

  @override
  Widget build(BuildContext context) => _Tile(
    name: tool.name,
    semantics: 'Open ${tool.name}',
    badge: PulseShapeBadge(shape: tool.shape, tone: tool.tone, icon: tool.icon, size: 48),
    onTap: () {
      UsageCounts.count(UsageEvent.homeTool);
      context.push(tool.route);
    },
  );
}

class _Tile extends StatelessWidget {
  const _Tile({required this.name, required this.semantics, required this.badge, required this.onTap});
  final String name;
  final String semantics;
  final Widget badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semantics,
      excludeSemantics: true,
      child: SizedBox(
        width: 96,
        child: PulseCard(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 10),
          radius: 24,
          onTap: onTap,
          child: Column(
            children: [
              badge,
              const SizedBox(height: 8),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: context.type.labelLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Watch this host
// ---------------------------------------------------------------------------

/// Whether [host] (lower case) has a finished ping run in History, i.e. this is
/// at least the second time it's been pinged.
final pingedBeforeProvider = StreamProvider.family<bool, String>((ref, host) {
  final db = ref.watch(databaseProvider);
  final q = db.select(db.sessions)
    ..where((s) => s.tool.equals(SessionTool.ping.name) & s.target.lower().equals(host))
    ..orderBy([(s) => OrderingTerm.desc(s.startedAt)])
    ..limit(1);
  return q.watch().map((rows) => rows.isNotEmpty);
});

/// Whether [host] (lower case) is already a Monitor target.
final monitoredProvider = StreamProvider.family<bool, String>((ref, host) {
  final db = ref.watch(databaseProvider);
  final q = db.select(db.monitorTargets)
    ..where((t) => t.host.lower().equals(host))
    ..limit(1);
  return q.watch().map((rows) => rows.isNotEmpty);
});

const kWatchHintDismissedKey = 'pulse.ping.watch_hint_dismissed';

/// Hosts whose "Watch this host" card was dismissed (lower case). Never asked
/// again for those.
final watchHintDismissedProvider = NotifierProvider<WatchHintDismissed, Set<String>>(WatchHintDismissed.new);

class WatchHintDismissed extends Notifier<Set<String>> {
  @override
  Set<String> build() => {...?ref.read(sharedPreferencesProvider).getStringList(kWatchHintDismissedKey)};

  void dismiss(String host) {
    state = {...state, host};
    ref.read(sharedPreferencesProvider).setStringList(kWatchHintDismissedKey, state.toList());
  }
}

/// Offers to monitor a host people keep coming back to: shown when [session]'s
/// host has been pinged before, isn't monitored and wasn't dismissed.
class WatchHostHint extends ConsumerWidget {
  const WatchHostHint({super.key, required this.session});
  final PingSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = session.host.trim().toLowerCase();
    final show =
        host.isNotEmpty &&
        (ref.watch(pingedBeforeProvider(host)).value ?? false) &&
        ref.watch(monitoredProvider(host)).value == false &&
        !ref.watch(watchHintDismissedProvider).contains(host);
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: show ? _card(context, ref, host) : const SizedBox(width: double.infinity),
    );
  }

  Widget _card(BuildContext context, WidgetRef ref, String host) {
    final c = context.colors;
    final on = c.onSecondaryContainer;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: PulseCard(
        color: c.secondaryContainer,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PulseShapeBadge(
                  shape: PulseShape.diamond,
                  tone: PulseTone.lavender,
                  icon: PulseIcons.monitor,
                  size: 40,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Watch ${session.title}?', style: context.type.titleMedium!.copyWith(color: on)),
                      const SizedBox(height: 2),
                      Text(
                        'Pulse can keep checking it in the background and tell you when it goes down.',
                        style: context.type.bodySmall!.copyWith(color: on),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: () => ref.read(watchHintDismissedProvider.notifier).dismiss(host),
                  child: const Text('Not now'),
                ),
                PulseButton(
                  label: 'Watch it',
                  icon: PulseIcons.monitor,
                  style: PulseButtonStyle.tonal,
                  size: PulseButtonSize.small,
                  onPressed: () {
                    UsageCounts.count(UsageEvent.watchHint);
                    showAddTargetSheet(context, host: session.host, name: session.name);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
