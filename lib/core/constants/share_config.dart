/// Everything about sharing and supporting Pulse lives here, so links, texts and
/// donation options change in one place without touching any screen.
library;

/// A way to support Pulse with money (shown on Settings › Support us).
class DonationOption {
  const DonationOption({required this.label, required this.description, required this.url});

  final String label;
  final String description;

  /// Opened in the browser after the usual confirmation.
  final String url;
}

abstract final class PulseShareConfig {
  static const appName = 'Pulse: Ping & Network Tools';
  static const tagline = 'Ping, traceroute, speed test, LAN scan and live monitoring in one app.';

  /// The link every share points to: the site sends people to the right store.
  static const websiteUrl = 'https://pulse.pranta.dev';
  static const playStoreUrl = 'https://play.google.com/store/apps/details?id=com.pranta.pulse';

  /// The iOS app (live since Dec 2026).
  static const appStoreUrl = 'https://apps.apple.com/app/id6837617016';

  /// The numeric App Store id (for the in-app review page on iOS / macOS).
  static const appStoreId = '6837617016';
  static const sourceUrl = 'https://github.com/theprantadutta/pulse_flutter_app';

  /// External donation links, shown on Support us only where the store tip jar
  /// isn't (desktop). Never on Android / iOS: Play and Apple require tips to go
  /// through their in-app purchase (see `services/store/tip_jar.dart`).
  static const donations = <DonationOption>[];

  /// Rows under "Spread the word" on Support us.
  static const showRateApp = true;
  static const showStarOnGitHub = true;
  static const showFeedback = true;

  /// Result cards and texts leave IP addresses out unless the user turns them
  /// on in the share preview.
  static const hideAddressesByDefault = true;

  /// Text for "Share Pulse".
  static String get shareAppText => 'I use $appName to check my connection. $tagline\n$websiteUrl';

  /// Last line of every shared result.
  static const resultFooter = 'Measured with Pulse · pulse.pranta.dev';
}
