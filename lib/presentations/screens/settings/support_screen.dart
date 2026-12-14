import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/share_config.dart';
import '../../../core/share/pulse_share.dart';
import '../../../core/widgets/pulse/pulse.dart';
import '../../../services/store/app_reviews.dart';
import '../../../services/store/tip_jar.dart';
import '../../navigation/destinations.dart';
import 'settings_screen.dart' show kDeveloper;
import 'settings_widgets.dart';

/// Settings › Support us. Kind first: say thank you to people who tipped,
/// explain plainly what a tip does before anyone pays, and never pressure
/// (everything in Pulse stays free).
///
/// Android / iOS: tips through the store ([TipJar]). Desktop: the links in
/// [PulseShareConfig.donations], or a note that tips live in the mobile apps.
class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});

  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted && ref.read(tipJarSupportedProvider)) ref.read(tipJarProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = !context.isCompact;
    final tips = ref.watch(tipJarProvider);
    final mobile = ref.watch(tipJarSupportedProvider);
    final hero = _Hero(thanked: tips.thanked, fresh: tips.justThanked);
    final donate = mobile ? const TipJarSection() : const _DesktopDonations();
    final spread = SettingsGroup(
      items: [
        (r) => SettingsValueItem(
          icon: PulseIcons.share,
          title: 'Share Pulse',
          subtitle: 'Send the app to a friend',
          chevron: true,
          onTap: () => shareApp(context),
        ),
        if (PulseShareConfig.showRateApp && AppReviews.storeUrl != null)
          (r) => SettingsValueItem(
            icon: PulseIcons.star,
            title: 'Rate Pulse',
            subtitle: 'A rating helps others find it',
            chevron: true,
            onTap: () => AppReviews.openStorePage(context),
          ),
        if (PulseShareConfig.showStarOnGitHub)
          (r) => SettingsValueItem(
            icon: PulseIcons.code,
            title: 'Star it on GitHub',
            subtitle: 'Pulse is open source',
            chevron: true,
            onTap: () => openExternalLink(context, PulseShareConfig.sourceUrl),
          ),
        if (PulseShareConfig.showFeedback)
          (r) => SettingsValueItem(
            icon: PulseIcons.help,
            title: 'Send feedback',
            subtitle: 'Ideas, bugs, anything',
            chevron: true,
            onTap: () => launchUrl(Uri(scheme: 'mailto', path: kDeveloper.email, query: 'subject=Pulse feedback')),
          ),
      ],
    );
    final results = SettingsGroup(
      items: [
        (r) => const SettingsValueItem(
          icon: PulseIcons.gauge,
          title: 'Share your results',
          subtitle:
              'Use the share button on Ping, Speed test, Traceroute, Packet loss or any run in History. '
              'IP addresses stay hidden unless you turn them on.',
        ),
      ],
    );

    final tipBlock = [
      PulseSectionLabel(tips.thanked > 0 ? 'Tip again' : 'Leave a tip'),
      donate,
      if (mobile) ...[const PulseSectionLabel('Where your tip goes'), const _WhereItGoes()],
      if (mobile) ...[const PulseSectionLabel('Good to know'), const _GoodToKnow()],
    ];
    final spreadBlock = [const PulseSectionLabel('Free ways to help'), spread, const SizedBox(height: 12), results];
    final List<Widget> children;
    if (wide) {
      children = [
        hero,
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: tipBlock),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: spreadBlock),
            ),
          ],
        ),
      ];
    } else {
      children = [hero, ...tipBlock, ...spreadBlock];
    }
    return PulsePage(title: 'Support us', backTo: Routes.settings, showBack: true, children: children);
  }
}

/// The top card. Before a tip: who makes Pulse and why tips matter. After one:
/// a thank-you that stays (counted on this device), bigger right after paying.
class _Hero extends StatelessWidget {
  const _Hero({required this.thanked, required this.fresh});
  final int thanked;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final supporter = thanked > 0;
    final bg = supporter ? c.tertiaryContainer : c.surfaceContainer;
    final on = supporter ? c.onTertiaryContainer : c.onSurface;
    final soft = supporter ? c.onTertiaryContainer.withValues(alpha: .8) : c.onSurfaceVariant;
    final (title, body) = switch ((supporter, fresh)) {
      (true, true) => (
        'Thank you so much!',
        'Your tip just arrived. It goes straight into keeping Pulse running and free for everyone. '
            'It means a lot.',
      ),
      (true, false) => (
        'Thank you for supporting Pulse',
        "You've tipped ${thanked == 1 ? 'once' : '$thanked times'}. People like you are why Pulse has no ads, "
            'no accounts and no tracking.',
      ),
      _ => (
        'Keep Pulse free',
        'Pulse is made by one person, ${kDeveloper.name}, with no ads, no accounts and no tracking. '
            'If it has helped you, a small tip keeps it going.',
      ),
    };
    return Semantics(
      liveRegion: fresh,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(32)),
        child: Stack(
          children: [
            // Soft shapes drifting in the corners.
            Positioned(
              top: -26,
              left: -22,
              child: PulseShapeBox(
                shape: PulseShape.clover8,
                color: PulseTone.lime.fill(context).withValues(alpha: .35),
                size: 92,
                spin: const Duration(seconds: 40),
              ),
            ),
            Positioned(
              bottom: -30,
              right: -18,
              child: PulseShapeBox(
                shape: PulseShape.cookie12,
                color: PulseTone.lavender.fill(context).withValues(alpha: .35),
                size: 110,
                spin: const Duration(seconds: 52),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
              child: Column(
                children: [
                  PulsePop(
                    key: ValueKey(fresh),
                    child: PulseShapeBox(
                      shape: PulseShape.cookie9,
                      color: PulseTone.pink.fill(context),
                      size: 96,
                      breathe: true,
                      child: PulseIcon(PulseIcons.heart, size: 44, color: PulseTone.pink.on(context)),
                    ),
                  ),
                  if (supporter) ...[
                    const SizedBox(height: 14),
                    PulsePill(
                      thanked == 1 ? 'Supporter' : 'Supporter · $thanked tips',
                      tone: PulsePillTone.inverse,
                      icon: PulseIcons.star,
                    ),
                  ],
                  const SizedBox(height: 16),
                  Semantics(
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: context.type.headlineMedium!.copyWith(color: on),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: context.type.bodyMedium!.copyWith(color: soft),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The three tips with the store's prices, or why they can't load.
class TipJarSection extends ConsumerWidget {
  const TipJarSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(tipJarProvider);
    final c = context.colors;
    switch (s.status) {
      case TipJarStatus.idle || TipJarStatus.loading:
        return const _Note(body: 'Getting prices from the store…', loading: true);
      case TipJarStatus.unavailable:
        return _Note(
          body:
              "The store isn't reachable right now, so tips can't load. They work in Pulse installed from "
              "${Platform.isIOS ? 'the App Store' : 'Google Play'} while you're online.",
          action: PulseButton(
            label: 'Try again',
            icon: PulseIcons.refresh,
            size: PulseButtonSize.small,
            style: PulseButtonStyle.outlined,
            onPressed: () => ref.read(tipJarProvider.notifier).load(),
          ),
        );
      case TipJarStatus.ready:
        break;
    }
    const looks = [
      (PulseShape.clover4, PulseTone.lime),
      (PulseShape.cookie7, PulseTone.lavender),
      (PulseShape.cookie9, PulseTone.pink),
    ];
    final tips = [
      for (final (i, t) in Tip.values.indexed)
        if (s.prices[t] != null) (tip: t, price: s.prices[t]!, look: looks[i]),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, t) in tips.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: _TipCard(
                    tip: t.tip,
                    price: t.price,
                    shape: t.look.$1,
                    tone: t.look.$2,
                    busy: s.buying == t.tip,
                    onTap: s.buying == null ? () => ref.read(tipJarProvider.notifier).buy(t.tip) : null,
                  ),
                ),
              ],
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: s.pending || s.error != null
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                  child: Text(
                    s.error ??
                        'Your tip is waiting for the payment to clear. The store finishes it on its own, '
                            'and the thank-you shows up here.',
                    style: context.type.bodySmall!.copyWith(color: s.error != null ? c.error : c.onSurfaceVariant),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _TipCard extends StatelessWidget {
  const _TipCard({
    required this.tip,
    required this.price,
    required this.shape,
    required this.tone,
    required this.busy,
    required this.onTap,
  });

  final Tip tip;
  final String price;
  final PulseShape shape;
  final PulseTone tone;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Tip $price, ${tip.label}',
      excludeSemantics: true,
      child: PulseCard(
        radius: 28,
        padding: const EdgeInsets.fromLTRB(10, 18, 10, 14),
        onTap: onTap,
        child: Column(
          children: [
            PulseShapeBadge(shape: shape, tone: tone, icon: PulseIcons.heart, size: 52),
            const SizedBox(height: 12),
            Text(
              tip.label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.type.titleSmall,
            ),
            const SizedBox(height: 2),
            Text(
              tip.blurb,
              textAlign: TextAlign.center,
              maxLines: 2,
              style: context.type.bodySmall!.copyWith(color: c.onSurfaceVariant),
            ),
            const Spacer(),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: busy
                  ? const SizedBox(
                      key: ValueKey('busy'),
                      height: 36,
                      child: Center(
                        child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
                      ),
                    )
                  : Container(
                      key: const ValueKey('price'),
                      height: 36,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(color: tone.fill(context), borderRadius: BorderRadius.circular(18)),
                      child: FittedBox(
                        child: Text(price, style: context.type.labelLarge!.copyWith(color: tone.on(context))),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What the money pays for, in plain words.
class _WhereItGoes extends StatelessWidget {
  const _WhereItGoes();

  @override
  Widget build(BuildContext context) {
    const rows = [
      (PulseIcons.server, 'The server behind Pulse', 'Public IP, Geo IP, router reports and the support inbox.'),
      (PulseIcons.code, 'Time to build', 'Fixing bugs, supporting more routers and adding new tools.'),
      (
        PulseIcons.shield,
        'Staying free and private',
        'No ads, no accounts, no trackers. Tips are what make that work.',
      ),
    ];
    return PulseSegmentedList(
      animate: false,
      children: [
        for (final (icon, title, body) in rows)
          PulseListItem(
            title: title,
            subtitle: body,
            subtitleMaxLines: 3,
            leading: PulseIcon(icon, size: 22, color: context.colors.primary),
          ),
      ],
    );
  }
}

/// Everything someone should know before paying.
class _GoodToKnow extends StatelessWidget {
  const _GoodToKnow();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final store = Platform.isIOS ? 'the App Store' : 'Google Play';
    final points = [
      'A tip is a one-time payment, never a subscription.',
      "It doesn't unlock anything. Every feature stays free for everyone, whether you tip or not.",
      'You pay through $store. Pulse never sees your card or payment details.',
      'Refunds go through $store, under its usual rules.',
      'Your thank-you is remembered on this device.',
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(color: c.surfaceContainer, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, p) in points.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: PulseIcon(PulseIcons.check, size: 18, color: c.tertiary),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(p, style: context.type.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Text(
            "Can't tip? That's completely fine. Sharing Pulse or rating it helps just as much.",
            style: context.type.bodyMedium!.copyWith(color: c.onSurface, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Desktop: external links when configured, otherwise where tips live.
class _DesktopDonations extends StatelessWidget {
  const _DesktopDonations();

  @override
  Widget build(BuildContext context) {
    const options = PulseShareConfig.donations;
    if (options.isNotEmpty) {
      return SettingsGroup(
        items: [
          for (final o in options)
            (r) => SettingsValueItem(
              icon: PulseIcons.gift,
              title: o.label,
              subtitle: o.description,
              chevron: true,
              onTap: () => openExternalLink(context, o.url),
            ),
        ],
      );
    }
    return const _Note(
      body: 'You can leave a tip from the Pulse app on Android or iPhone. Sharing Pulse helps just as much.',
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.body, this.loading = false, this.action});
  final String body;
  final bool loading;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: c.surfaceContainer, borderRadius: BorderRadius.circular(28)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const PulseShapeBadge(shape: PulseShape.clover4, tone: PulseTone.lime, icon: PulseIcons.gift, size: 52),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(body, style: context.type.bodyMedium!.copyWith(color: c.onSurfaceVariant)),
                if (action != null) ...[const SizedBox(height: 12), action!],
              ],
            ),
          ),
          if (loading) ...[
            const SizedBox(width: 12),
            const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4)),
          ],
        ],
      ),
    );
  }
}
