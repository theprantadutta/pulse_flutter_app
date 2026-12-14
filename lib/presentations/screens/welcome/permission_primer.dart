import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/widgets/pulse/pulse.dart';
import '../../../services/background/background_service.dart';
import '../../../services/background/notifications.dart';

// Say why before the system asks. A bare system prompt with no context gets
// "Don't allow", and on Android 13+ two refusals block it for good. Each primer
// shows only when the permission isn't granted yet, then asks the system.

/// One sentence of "why", then Allow / Not now. True when the person tapped
/// Allow.
Future<bool> _prime(
  BuildContext context, {
  required PulseIcons icon,
  required String title,
  required String message,
  String allow = 'Allow',
}) async {
  final ok = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    useRootNavigator: true,
    constraints: const BoxConstraints(maxWidth: 520),
    builder: (context) {
      final c = context.colors;
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: PulseShapeBadge(shape: PulseShape.cookie9, tone: PulseTone.lavender, icon: icon, size: 56),
            ),
            const SizedBox(height: 14),
            Semantics(
              header: true,
              child: Text(title, textAlign: TextAlign.center, style: context.type.titleLarge),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.type.bodyMedium!.copyWith(color: c.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            PulseButton(label: allow, size: PulseButtonSize.large, onPressed: () => Navigator.of(context).pop(true)),
            const SizedBox(height: 4),
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Not now')),
          ],
        ),
      );
    },
  );
  return ok ?? false;
}

bool get _mobile => Platform.isAndroid || Platform.isIOS;

/// Notifications, explained first. [why] finishes "Pulse uses notifications
/// to …". Returns whether notifications are allowed afterwards.
Future<bool> primeNotifications(BuildContext context, {required String why}) async {
  if (!_mobile) return PulseNotifications.requestPermission();
  if (await Permission.notification.isGranted) return true;
  if (!context.mounted) return false;
  final allow = await _prime(
    context,
    icon: PulseIcons.bell,
    title: 'Allow notifications?',
    message: 'Pulse uses notifications to $why. Nothing else, and never ads.',
  );
  if (!allow) return false;
  final granted = await PulseNotifications.requestPermission();
  if (!granted && await Permission.notification.isPermanentlyDenied) await openAppSettings();
  return granted;
}

/// What background monitoring needs on Android: notifications (the service's
/// own notification and alerts) and an exemption from battery optimisation,
/// each explained before the system asks.
Future<void> primeBackgroundMonitor(BuildContext context) async {
  if (!BackgroundMonitor.supported) return;
  await primeNotifications(context, why: 'tell you when a host goes down, and to show that monitoring is running');
  if (!Platform.isAndroid || !context.mounted) return;
  if (await FlutterForegroundTask.isIgnoringBatteryOptimizations || !context.mounted) return;
  final allow = await _prime(
    context,
    icon: PulseIcons.monitor,
    title: 'Keep checking in the background?',
    message:
        'Android pauses apps to save battery, which would stop Pulse checking your hosts while it is closed. '
        'On the next screen, allow Pulse to keep running. Checks are small and use very little battery.',
    allow: 'Continue',
  );
  if (allow) await FlutterForegroundTask.requestIgnoreBatteryOptimization();
}
