import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../presentations/screens/ping/ping_configure.dart' show gatewayProvider;
import '../services/net/connection_check.dart';
import '../services/net/ping_prober.dart';
import '../services/usage_counts.dart';
import 'ping_provider.dart';

/// Rounds of pings per check, and the gap between rounds (~3 s in all).
const kCheckRounds = 8;
const kCheckGap = Duration(milliseconds: 300);

@immutable
class ConnectionCheckState {
  const ConnectionCheckState({
    this.running = false,
    this.router,
    this.internet = const [],
    this.dnsOk,
    this.result,
    this.noRouter = false,
  });

  final bool running;
  final CheckLeg? router;
  final List<CheckLeg> internet;

  /// Null until the name lookup finished.
  final bool? dnsOk;
  final CheckResult? result;

  /// No router address was found (mobile data, or not connected).
  final bool noRouter;

  bool get started => running || result != null;

  ConnectionCheckState copyWith({
    bool? running,
    CheckLeg? router,
    List<CheckLeg>? internet,
    bool? dnsOk,
    CheckResult? result,
    bool? noRouter,
  }) => ConnectionCheckState(
    running: running ?? this.running,
    router: router ?? this.router,
    internet: internet ?? this.internet,
    dnsOk: dnsOk ?? this.dnsOk,
    result: result ?? this.result,
    noRouter: noRouter ?? this.noRouter,
  );
}

/// The name lookup the check runs (overridable in tests).
final dnsCheckProvider = Provider<Future<bool> Function()>((ref) => checkDns);

/// "Check my connection" (Ping home, the welcome sheet).
final connectionCheckProvider = NotifierProvider<ConnectionCheck, ConnectionCheckState>(ConnectionCheck.new);

class ConnectionCheck extends Notifier<ConnectionCheckState> {
  /// Bumped per run so a stale run stops writing.
  int _run = 0;

  @override
  ConnectionCheckState build() {
    ref.onDispose(() => _run++);
    return const ConnectionCheckState();
  }

  Future<void> run() async {
    final run = ++_run;
    UsageCounts.count(UsageEvent.checkRun);
    state = const ConnectionCheckState(running: true);
    String? gateway;
    try {
      gateway = await ref.refresh(gatewayProvider.future).timeout(const Duration(seconds: 4));
    } on Object {
      gateway = null;
    }
    if (run != _run) return;
    var router = gateway == null ? null : CheckLeg(label: 'Your router', host: gateway);
    var internet = const [CheckLeg(label: 'Cloudflare', host: '1.1.1.1'), CheckLeg(label: 'Google', host: '8.8.8.8')];
    state = state.copyWith(router: router, internet: internet, noRouter: gateway == null);

    final prober = ref.read(pingProberProvider);
    final dns = ref.read(dnsCheckProvider)();
    for (var i = 0; i < kCheckRounds; i++) {
      final legs = [?router, ...internet];
      final results = await Future.wait(
        legs.map(
          (l) => prober
              .probe(l.host, timeout: const Duration(seconds: 1))
              .catchError((Object _) => const ProbeResult(status: ProbeStatus.timeout)),
        ),
      );
      if (run != _run) return;
      var k = 0;
      if (router != null) router = router.add(results[k++]);
      internet = [for (final l in internet) l.add(results[k++])];
      state = state.copyWith(router: router, internet: internet);
      if (i < kCheckRounds - 1) await Future<void>.delayed(kCheckGap);
      if (run != _run) return;
    }
    final dnsOk = await dns;
    if (run != _run) return;
    state = state.copyWith(
      running: false,
      dnsOk: dnsOk,
      result: diagnose(router: router, internet: internet, dnsOk: dnsOk),
    );
  }

  /// Back to the start (the sheet closed).
  void reset() {
    _run++;
    state = const ConnectionCheckState();
  }
}
