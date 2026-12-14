import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/services/net/connection_check.dart';
import 'package:pulse/services/net/ping_prober.dart';

/// A leg with [n] probes: [ok] of them answered in [ms].
CheckLeg leg(String host, {int n = 8, int? ok, double ms = 5}) {
  var l = CheckLeg(label: host, host: host);
  for (var i = 0; i < n; i++) {
    l = l.add(
      i < (ok ?? n)
          ? ProbeResult(status: ProbeStatus.ok, rttMs: ms, from: host)
          : const ProbeResult(status: ProbeStatus.timeout),
    );
  }
  return l;
}

void main() {
  final fastNet = [leg('1.1.1.1', ms: 20), leg('8.8.8.8', ms: 30)];

  test('all fast: good', () {
    final r = diagnose(router: leg('192.168.0.1', ms: 3), internet: fastNet, dnsOk: true);
    expect(r.verdict, CheckVerdict.good);
    expect(r.message, contains('3 ms'));
  });

  test("a router that doesn't answer pings but the internet works is still good", () {
    final r = diagnose(router: leg('192.168.0.1', ok: 0), internet: fastNet, dnsOk: true);
    expect(r.verdict, CheckVerdict.good);
    expect(r.message, contains("doesn't reply to pings"));
  });

  test('nothing answers: router down', () {
    final r = diagnose(router: leg('192.168.0.1', ok: 0), internet: [leg('1.1.1.1', ok: 0)], dnsOk: false);
    expect(r.verdict, CheckVerdict.routerDown);
  });

  test('router answers, internet does not: provider side', () {
    final r = diagnose(
      router: leg('192.168.0.1'),
      internet: [leg('1.1.1.1', ok: 0), leg('8.8.8.8', ok: 0)],
      dnsOk: false,
    );
    expect(r.verdict, CheckVerdict.internetDown);
  });

  test('addresses answer but names do not: DNS', () {
    final r = diagnose(router: leg('192.168.0.1'), internet: fastNet, dnsOk: false);
    expect(r.verdict, CheckVerdict.dnsDown);
  });

  test('slow or lossy router: Wi-Fi', () {
    expect(diagnose(router: leg('r', ms: 80), internet: fastNet, dnsOk: true).verdict, CheckVerdict.wifiSlow);
    expect(diagnose(router: leg('r', ok: 6), internet: fastNet, dnsOk: true).verdict, CheckVerdict.wifiSlow);
  });

  test('fast router, slow internet: provider', () {
    final r = diagnose(router: leg('r'), internet: [leg('1.1.1.1', ms: 300), leg('8.8.8.8', ms: 280)], dnsOk: true);
    expect(r.verdict, CheckVerdict.internetSlow);
    expect(r.message, contains('280 ms'));
  });

  test('one resolver blocked is not a slow internet', () {
    final r = diagnose(router: leg('r'), internet: [leg('1.1.1.1', ok: 0), leg('8.8.8.8', ms: 25)], dnsOk: true);
    expect(r.verdict, CheckVerdict.good);
  });

  test('no router: mobile data or offline', () {
    expect(diagnose(router: null, internet: fastNet, dnsOk: true).verdict, CheckVerdict.good);
    expect(diagnose(router: null, internet: [leg('1.1.1.1', ok: 0)], dnsOk: false).verdict, CheckVerdict.noNetwork);
  });

  test('one lost reply out of 8 is noise, not a problem', () {
    final r = diagnose(
      router: leg('r'),
      internet: [leg('1.1.1.1', ok: 5, ms: 11), leg('8.8.8.8', ok: 7, ms: 44)],
      dnsOk: true,
    );
    expect(r.verdict, CheckVerdict.good);
  });

  test('fast but lossy internet says replies go missing, not slow', () {
    final r = diagnose(
      router: leg('r'),
      internet: [leg('1.1.1.1', ok: 5, ms: 11), leg('8.8.8.8', ok: 5, ms: 20)],
      dnsOk: true,
    );
    expect(r.verdict, CheckVerdict.internetSlow);
    expect(r.title, contains('dropping replies'));
    expect(r.message, contains('38%'));
  });
}
