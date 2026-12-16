import 'dart:async';

import 'package:flutter/services.dart';

const MethodChannel _linkChannel = MethodChannel('dev.sumi.vpn/subscription-links');
const MethodChannel _systemChannel = MethodChannel('dev.sumi.vpn/system');

/// Opens an external https, http, or tg link through the Android activity.
Future<bool> openExternalUrl(String url) async {
  try {
    await _linkChannel.invokeMethod<void>('open', {'url': url});
    return true;
  } catch (_) {
    return false;
  }
}

Future<bool> openVpnSettings() async {
  try {
    await _systemChannel.invokeMethod<void>('openVpnSettings');
    return true;
  } catch (_) {
    return openExternalUrl('https://t.me/sumivpnbot');
  }
}

Future<bool> openAppSettings() async {
  try {
    await _systemChannel.invokeMethod<void>('openAppSettings');
    return true;
  } catch (_) {
    return false;
  }
}

class SumiInstalledApp {
  const SumiInstalledApp({required this.packageName, required this.label});

  final String packageName;
  final String label;
}

/// Returns launchable apps on the device. Android 11+ needs the `<queries>`
/// entry for MAIN/LAUNCHER intents declared in AndroidManifest.xml.
Future<List<SumiInstalledApp>> loadInstalledApps() async {
  try {
    final raw = await _systemChannel.invokeMethod<List<dynamic>>(
      'getInstalledApps',
    );
    if (raw == null) return const [];
    final apps = <SumiInstalledApp>[];
    for (final item in raw) {
      if (item is Map) {
        final packageName = item['package']?.toString() ?? '';
        if (packageName.isEmpty) continue;
        apps.add(
          SumiInstalledApp(
            packageName: packageName,
            label: item['label']?.toString() ?? packageName,
          ),
        );
      }
    }
    return apps;
  } catch (_) {
    return const [];
  }
}
