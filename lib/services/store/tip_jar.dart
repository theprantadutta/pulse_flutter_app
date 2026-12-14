import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_inapp_purchase/flutter_inapp_purchase.dart' as iap;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/settings_provider.dart';
import '../usage_counts.dart';

/// Tips through Google Play Billing / App Store in-app purchase
/// (flutter_inapp_purchase). Store policy requires that money for the developer
/// goes through the store, so no external donation links on Android / iOS.
///
/// A tip is a consumable that unlocks nothing: everything in Pulse stays free.
/// Nothing is verified on a server because nothing is granted; a finished
/// purchase only bumps the local thank-you count.

/// The products, one id per store (create them with these exact ids in Play
/// Console and App Store Connect, type consumable).
enum Tip {
  small('pulse_tip_small', 'A coffee', 'A small thank-you'),
  medium('pulse_tip_medium', 'A lunch', 'Keeps the server on'),
  large('pulse_tip_large', 'A big thanks', 'Funds new tools');

  const Tip(this.sku, this.label, this.blurb);
  final String sku;
  final String label;
  final String blurb;

  static Tip? fromSku(String sku) => values.where((t) => t.sku == sku).firstOrNull;
}

enum TipJarStatus { idle, loading, ready, unavailable }

@immutable
class TipJarState {
  const TipJarState({
    this.status = TipJarStatus.idle,
    this.prices = const {},
    this.buying,
    this.pending = false,
    this.thanked = 0,
    this.justThanked = false,
    this.error,
  });

  final TipJarStatus status;

  /// The store's localized price per tip ("$0.99", "৳120.00").
  final Map<Tip, String> prices;

  /// The tip whose purchase sheet is open.
  final Tip? buying;

  /// A purchase is waiting for payment (cash, slow card): the store finishes it later.
  final bool pending;

  /// Tips ever finished on this device.
  final int thanked;

  /// A tip finished during this visit (shows the thank-you card).
  final bool justThanked;
  final String? error;

  TipJarState copyWith({
    TipJarStatus? status,
    Map<Tip, String>? prices,
    Tip? Function()? buying,
    bool? pending,
    int? thanked,
    bool? justThanked,
    String? Function()? error,
  }) => TipJarState(
    status: status ?? this.status,
    prices: prices ?? this.prices,
    buying: buying == null ? this.buying : buying(),
    pending: pending ?? this.pending,
    thanked: thanked ?? this.thanked,
    justThanked: justThanked ?? this.justThanked,
    error: error == null ? this.error : error(),
  );
}

const kTipsThankedKey = 'pulse.tips.thanked';

/// Only the stores Pulse is sold through take in-app purchases. Desktop builds
/// are distributed outside the Mac App Store / Microsoft Store IAP, so no tips there.
bool get tipJarSupported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// [tipJarSupported], overridable so tests can render the mobile page.
final tipJarSupportedProvider = Provider<bool>((ref) => tipJarSupported);

final tipJarProvider = NotifierProvider<TipJar, TipJarState>(TipJar.new);

class TipJar extends Notifier<TipJarState> {
  StreamSubscription<iap.Purchase>? _updates;
  StreamSubscription<iap.PurchaseError>? _errors;
  bool _connected = false;

  iap.FlutterInappPurchase get _store => iap.FlutterInappPurchase.instance;

  @override
  TipJarState build() {
    ref.onDispose(() {
      _updates?.cancel();
      _errors?.cancel();
      if (_connected) unawaited(_store.endConnection().catchError((Object _) => false));
    });
    final thanked = ref.read(sharedPreferencesProvider).getInt(kTipsThankedKey) ?? 0;
    return TipJarState(
      thanked: thanked,
      status: ref.read(tipJarSupportedProvider) ? TipJarStatus.idle : TipJarStatus.unavailable,
    );
  }

  /// Connects to the store and loads prices (Support us opened). Safe to call again.
  Future<void> load() async {
    if (!ref.read(tipJarSupportedProvider)) return;
    if (state.status == TipJarStatus.loading || state.status == TipJarStatus.ready) return;
    state = state.copyWith(status: TipJarStatus.loading, error: () => null);
    try {
      if (!_connected) {
        _updates = _store.purchaseUpdatedListener.listen(_onPurchase);
        _errors = _store.purchaseErrorListener.listen(_onError);
        _connected = await _store.initConnection();
      }
      if (!_connected) throw StateError('store not available');
      final products = await _store.fetchProducts<iap.ProductCommon>(
        skus: [for (final t in Tip.values) t.sku],
        type: iap.ProductQueryType.InApp,
      );
      final prices = <Tip, String>{};
      for (final p in products) {
        final tip = Tip.fromSku(p.id);
        // Products not set up (or not active) in the store come back without a price: skip them.
        if (tip != null && p.displayPrice.trim().isNotEmpty) prices[tip] = p.displayPrice;
      }
      if (prices.isEmpty) throw StateError('no tip products');
      state = state.copyWith(status: TipJarStatus.ready, prices: prices);
      // A tip paid while Pulse was closed (or before it was finished): finish it now.
      final open = await _store.getAvailablePurchases();
      for (final p in open) {
        await _onPurchase(p);
      }
    } on Object catch (e) {
      debugPrint('TipJar: $e');
      state = state.copyWith(status: TipJarStatus.unavailable);
    }
  }

  Future<void> buy(Tip tip) async {
    if (state.status != TipJarStatus.ready || state.buying != null) return;
    state = state.copyWith(buying: () => tip, error: () => null, pending: false);
    try {
      await _store.requestPurchaseWithBuilder(
        build: (b) => b
          ..type = iap.ProductQueryType.InApp
          ..android.skus = [tip.sku]
          ..ios.sku = tip.sku,
      );
      // The result arrives on purchaseUpdatedListener / purchaseErrorListener.
    } on iap.PurchaseError catch (e) {
      _onError(e);
    } on Object catch (e) {
      debugPrint('TipJar: $e');
      state = state.copyWith(buying: () => null, error: () => "The store couldn't start the purchase. Try again.");
    }
  }

  Future<void> _onPurchase(iap.Purchase p) async {
    if (Tip.fromSku(p.productId) == null) return;
    if (p.purchaseState == iap.PurchaseState.Pending) {
      state = state.copyWith(buying: () => null, pending: true);
      return;
    }
    if (p.purchaseState != iap.PurchaseState.Purchased) return;
    try {
      // Consumable: the same tip can be given again.
      await _store.finishTransaction(purchase: p, isConsumable: true);
    } on Object catch (e) {
      // Not finished: the store delivers it again next time and it's counted then.
      debugPrint('TipJar finish: $e');
      state = state.copyWith(buying: () => null);
      return;
    }
    final thanked = state.thanked + 1;
    await ref.read(sharedPreferencesProvider).setInt(kTipsThankedKey, thanked);
    UsageCounts.count(UsageEvent.tipDone);
    state = state.copyWith(buying: () => null, pending: false, thanked: thanked, justThanked: true);
  }

  void _onError(iap.PurchaseError e) {
    final message = switch (e.code) {
      iap.ErrorCode.UserCancelled => null,
      iap.ErrorCode.AlreadyOwned => 'The store is still finishing your last tip. Open this page again in a moment.',
      iap.ErrorCode.NetworkError => 'No connection to the store. Try again when you are online.',
      _ => "The purchase didn't go through. Try again in a moment.",
    };
    state = state.copyWith(buying: () => null, error: () => message);
  }
}
