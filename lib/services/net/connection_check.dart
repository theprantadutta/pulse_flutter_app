import 'dart:async';
import 'dart:io';

import 'ping_prober.dart';

/// "Check my connection": pings the router and two public resolvers at once
/// and asks the system resolver for a name, then says in plain words where a
/// problem is (Wi-Fi / router, the internet provider, or DNS).
///
/// The verdict is worked out by [diagnose], which is pure so it can be tested.

/// One hop of the check: what was pinged and how it answered.
class CheckLeg {
  const CheckLeg({required this.label, required this.host, this.sent = 0, this.received = 0, this.rtts = const []});

  final String label;
  final String host;
  final int sent;
  final int received;
  final List<double> rtts;

  bool get answered => received > 0;
  double get lossPct => sent == 0 ? 0 : (sent - received) / sent * 100;
  double? get avgMs => rtts.isEmpty ? null : rtts.reduce((a, b) => a + b) / rtts.length;

  CheckLeg add(ProbeResult r) => CheckLeg(
    label: label,
    host: host,
    sent: sent + 1,
    received: received + (r.status == ProbeStatus.ok ? 1 : 0),
    rtts: [...rtts, if (r.status == ProbeStatus.ok && r.rttMs != null) r.rttMs!],
  );
}

enum CheckVerdict {
  /// Everything answered quickly.
  good,

  /// No router address: not on Wi-Fi or Ethernet.
  noNetwork,

  /// The router doesn't answer and neither does the internet.
  routerDown,

  /// The router answers, the internet doesn't: the provider's side.
  internetDown,

  /// Addresses answer but names don't resolve.
  dnsDown,

  /// The router is slow or drops replies: Wi-Fi signal or a busy router.
  wifiSlow,

  /// The router is fine; the internet is slow or drops replies.
  internetSlow,
}

class CheckResult {
  const CheckResult(this.verdict, this.title, this.message);
  final CheckVerdict verdict;
  final String title;
  final String message;

  bool get ok => verdict == CheckVerdict.good;
}

/// Thresholds: a home router normally answers in a few ms over Wi-Fi.
const kRouterSlowMs = 40.0;
const kInternetSlowMs = 150.0;

/// 8 probes per leg: one lost reply (12.5%) is noise, two or more (25%) is a problem.
const kLossBadPct = 20.0;

/// The plain-words verdict for a finished check. [router] is null when there
/// is no router address (no Wi-Fi / Ethernet).
CheckResult diagnose({required CheckLeg? router, required List<CheckLeg> internet, required bool dnsOk}) {
  final online = internet.any((l) => l.answered);
  if (router == null) {
    if (online) {
      return CheckResult(
        dnsOk ? CheckVerdict.good : CheckVerdict.dnsDown,
        dnsOk ? 'Your internet works' : "Names aren't loading",
        dnsOk
            ? "You're online, probably on mobile data: there's no router to check."
            : "The internet answers, but looking up names fails. Websites won't open until DNS works again: "
                  'try turning mobile data off and on.',
      );
    }
    return const CheckResult(
      CheckVerdict.noNetwork,
      "You're not connected",
      'Pulse found no router and nothing on the internet answers. Connect to Wi-Fi or turn on mobile data.',
    );
  }
  if (!router.answered && !online) {
    return const CheckResult(
      CheckVerdict.routerDown,
      "Your router isn't answering",
      'Nothing on your network or the internet replied. Check that Wi-Fi is on and you are close to the router, '
          'then try restarting the router.',
    );
  }
  if (!online) {
    return const CheckResult(
      CheckVerdict.internetDown,
      'Your Wi-Fi is fine, the internet is down',
      "Your router answers, but nothing past it does. The problem is on your internet provider's side or the "
          "router's connection to it. Restarting the router or modem often helps; otherwise call your provider.",
    );
  }
  if (!dnsOk) {
    return const CheckResult(
      CheckVerdict.dnsDown,
      "Names aren't loading",
      'Your connection works, but looking up website names fails, so pages won\'t open. Restart the router, or set '
          'its DNS to 1.1.1.1 or 8.8.8.8.',
    );
  }
  final routerAvg = router.avgMs;
  final routerBad = router.answered && ((routerAvg ?? 0) > kRouterSlowMs || router.lossPct >= kLossBadPct);
  if (routerBad) {
    return CheckResult(
      CheckVerdict.wifiSlow,
      'Your Wi-Fi is the weak spot',
      'Your router takes ${routerAvg == null ? 'long' : '${routerAvg.round()} ms'} to answer'
          '${router.lossPct >= kLossBadPct ? ' and drops ${router.lossPct.round()}% of replies' : ''}. Move closer '
          'to it, or check whether something on your network is using a lot of bandwidth.',
    );
  }
  final best = internet.where((l) => l.answered).toList()..sort((a, b) => (a.avgMs ?? 1e9).compareTo(b.avgMs ?? 1e9));
  final fastest = best.first;
  final loss = internet.map((l) => l.lossPct).reduce((a, b) => a < b ? a : b);
  final slow = (fastest.avgMs ?? 0) > kInternetSlowMs;
  if (slow || loss >= kLossBadPct) {
    return CheckResult(
      CheckVerdict.internetSlow,
      slow ? 'Your Wi-Fi is fine, the internet is slow' : 'Your Wi-Fi is fine, the internet is dropping replies',
      slow
          ? 'Your router answers quickly, but the internet takes ${fastest.avgMs?.round() ?? '?'} ms'
                '${loss >= kLossBadPct ? ' and drops ${loss.round()}% of replies' : ''}. That is on your internet '
                "provider's side. A speed test shows how much bandwidth you're getting."
          : 'Your router answers every time, but ${loss.round()}% of replies from the internet go missing. That '
                "usually means a busy or unstable line on your internet provider's side. Check again in a minute; "
                'if it keeps happening, tell your provider.',
    );
  }
  return CheckResult(
    CheckVerdict.good,
    'Everything looks good',
    router.answered
        ? 'Your router answers in ${routerAvg!.round()} ms and the internet in ${fastest.avgMs!.round()} ms. '
              'If something still feels slow, try a speed test.'
        : "The internet answers in ${fastest.avgMs!.round()} ms. Your router doesn't reply to pings, which many "
              "routers don't, but everything past it works.",
  );
}

/// Asks the system resolver for a well-known name. True when it resolves.
Future<bool> checkDns({Duration timeout = const Duration(seconds: 4)}) async {
  try {
    final r = await InternetAddress.lookup('cloudflare.com').timeout(timeout);
    return r.isNotEmpty;
  } on Object {
    return false;
  }
}
