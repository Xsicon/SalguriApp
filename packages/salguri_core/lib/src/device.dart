import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'device_stable_id_stub.dart' if (dart.library.io) 'device_stable_id_io.dart';

/// This app on this device, as the backend sees it: an id, the platform and
/// the version. Sent on every call (X-Device-Id, X-App-Platform,
/// X-App-Version).
///
/// The id is made from an id of the device that outlives uninstalling the
/// app (see [stableDeviceId]), so reinstalling or updating the app is still
/// the same device in Active Sessions rather than a new one each time.
/// It is hashed with the app's package name: the backend never sees the
/// device's own id, and the customer and business apps stay separate.
class DeviceIdentity {
  const DeviceIdentity({required this.deviceId, required this.platform, required this.appVersion});

  final String deviceId;

  /// android | ios | web | windows | macos
  final String platform;

  /// e.g. 1.4.2
  final String appVersion;

  static const _key = 'salguri.device_id';

  /// The id this install used before, while the backend hasn't yet been told
  /// that this id replaces it (see Salguri._registerDevice).
  static const replacedKey = 'salguri.device_id_replaced';

  static Future<DeviceIdentity> load() async {
    final prefs = await SharedPreferences.getInstance();
    final info = await PackageInfo.fromPlatform();
    final stored = prefs.getString(_key);
    final stable = await stableDeviceId();
    var id = stored;
    if (stable != null) {
      id = sha256.convert(utf8.encode('salguri:${info.packageName}:$stable')).toString().substring(0, 32);
      if (stored != null && stored != id) await prefs.setString(replacedKey, stored);
    }
    id ??= randomId();
    if (id != stored) await prefs.setString(_key, id);
    return DeviceIdentity(deviceId: id, platform: currentPlatform(), appVersion: info.version);
  }

  static String currentPlatform() {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => 'android',
      TargetPlatform.iOS => 'ios',
      TargetPlatform.macOS => 'macos',
      TargetPlatform.windows => 'windows',
      _ => 'web',
    };
  }
}

final _random = Random.secure();

/// 128 random bits as 32 hex characters: device ids, idempotency keys, local ids.
String randomId() => List.generate(16, (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
