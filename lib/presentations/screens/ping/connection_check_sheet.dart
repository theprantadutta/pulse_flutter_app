import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/widgets/pulse/pulse.dart';
import '../../../providers/connection_check_provider.dart';
import '../../../services/net/connection_check.dart';
import '../../navigation/destinations.dart';

/// "Check my connection": opens the sheet and starts the check.
Future<void> showConnectionCheck(BuildContext context, WidgetRef ref) async {
  final check = ref.read(connectionCheckProvider.notifier);
  check.run();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    useRootNavigator: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => const ConnectionCheckSheet(),
  );
  check.reset();
}

class ConnectionCheckSheet extends ConsumerWidget {
  const ConnectionCheckSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(connectionCheckProvider);
    final c = context.colors;
    final result = s.result;
    final progress = s.result != null
        ? 1.0
        : ([?s.router, ...s.internet].fold<int>(0, (a, l) => a + l.sent) /
                  (([?s.router, ...s.internet].length).clamp(1, 9) * kCheckRounds))
              .clamp(0.0, 1.0);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const PulseShapeBadge(shape: PulseShape.cookie9, tone: PulseTone.pink, icon: PulseIcons.signal),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: Text('Check my connection', style: context.type.headlineSmall)),
                    Text(
                      result == null ? 'Pinging your router and the internet…' : 'Done in a few seconds',
                      style: context.type.bodySmall!.copyWith(color: c.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          WavyProgress(value: progress, activeColor: c.primary),
          const SizedBox(height: 14),
          PulseSegmentedList(
            animate: false,
            children: [
              if (s.noRouter)
                PulseListItem(
                  title: 'Your router',
                  subtitle: 'Not on Wi-Fi or Ethernet',
                  leading: PulseIcon(PulseIcons.router, size: 22, color: c.onSurfaceVariant),
                  trailing: Text('—', style: context.type.titleMedium),
                )
              else
                _LegRow(leg: s.router, icon: PulseIcons.router, running: s.running),
              for (final l in s.internet) _LegRow(leg: l, icon: PulseIcons.globe, running: s.running),
              PulseListItem(
                title: 'Website names (DNS)',
                subtitle: 'Looks up cloudflare.com',
                leading: PulseIcon(PulseIcons.search, size: 22, color: c.onSurfaceVariant),
                trailing: switch (s.dnsOk) {
                  null => const _Dots(),
                  true => PulseIcon(PulseIcons.check, size: 22, color: context.pulse.latFast),
                  false => PulseIcon(PulseIcons.x, size: 22, color: c.error),
                },
              ),
            ],
          ),
          if (result != null) ...[
            const SizedBox(height: 14),
            _Verdict(result: result),
            const SizedBox(height: 14),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                PulseButton(
                  label: 'Check again',
                  icon: PulseIcons.refresh,
                  style: PulseButtonStyle.outlined,
                  onPressed: () => ref.read(connectionCheckProvider.notifier).run(),
                ),
                PulseButton(
                  label: 'Run a speed test',
                  icon: PulseIcons.gauge,
                  style: PulseButtonStyle.tonal,
                  onPressed: () {
                    final router = GoRouter.of(context);
                    Navigator.of(context).pop();
                    router.push(Routes.speed);
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LegRow extends StatelessWidget {
  const _LegRow({required this.leg, required this.icon, required this.running});
  final CheckLeg? leg;
  final PulseIcons icon;
  final bool running;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l = leg;
    final avg = l?.avgMs;
    final Widget trailing;
    if (l == null || (l.sent == 0 && running)) {
      trailing = const _Dots();
    } else if (!l.answered) {
      trailing = Text(running ? '…' : 'No reply', style: context.type.titleSmall!.copyWith(color: c.error));
    } else {
      trailing = PulseNumber(
        fmtMs(avg),
        unit: 'ms',
        unitScale: .6,
        style: pulseNumber(18).copyWith(color: context.pulse.latencyColor(avg)),
      );
    }
    return PulseListItem(
      title: l?.label ?? 'Your router',
      subtitle: l == null
          ? 'Finding it…'
          : l.sent == 0
          ? l.host
          : '${l.host} · ${l.received}/${l.sent} replies',
      leading: PulseIcon(icon, size: 22, color: c.onSurfaceVariant),
      trailing: trailing,
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict({required this.result});
  final CheckResult result;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final good = result.ok;
    final bg = good ? c.tertiaryContainer : c.secondaryContainer;
    final on = good ? c.onTertiaryContainer : c.onSecondaryContainer;
    return Semantics(
      liveRegion: true,
      child: PulseCard(
        color: bg,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PulseIcon(good ? PulseIcons.check : PulseIcons.info, size: 22, color: on),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(result.title, style: context.type.titleMedium!.copyWith(color: on)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(result.message, style: context.type.bodyMedium!.copyWith(color: on)),
          ],
        ),
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 20,
    height: 20,
    child: CircularProgressIndicator(strokeWidth: 2.4, color: context.colors.onSurfaceVariant),
  );
}
