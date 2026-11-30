import 'dart:io';

import 'package:flutter/services.dart';
import 'package:win32_registry/win32_registry.dart';

const _channel = MethodChannel('salguri/device');

/// An id of this device that outlives uninstalling the app, or null when the
/// platform has none.
///  • Android: Settings.Secure.ANDROID_ID (same for every reinstall of this
///    app on this phone, until a factory reset).
///  • iOS: an id kept in the Keychain, which stays after the app is deleted.
///  • Windows: the machine's MachineGuid.
Future<String?> stableDeviceId() async {
  try {
    if (Platform.isAndroid || Platform.isIOS) {
      final id = await _channel.invokeMethod<String>('stableId');
      return (id == null || id.isEmpty) ? null : id;
    }
    if (Platform.isWindows) {
      final key = Registry.openPath(RegistryHive.localMachine, path: r'SOFTWARE\Microsoft\Cryptography');
      try {
        final id = key.getStringValue('MachineGuid');
        return (id == null || id.isEmpty) ? null : id;
      } finally {
        key.close();
      }
    }
  } catch (_) {
    // Not available (older app build, tests): fall back to the per-install id.
  }
  return null;
}
