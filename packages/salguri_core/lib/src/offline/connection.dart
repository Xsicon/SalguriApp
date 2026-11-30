import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Whether the device has a connection, for the offline banner and for
/// sending what was queued the moment it comes back.
///
/// The phone's own report is only a hint (a Wi-Fi network can have no
/// internet), so the API client also reports what actually happened:
/// [reportReached] after any answer, [reportUnreachable] after none.
class Connection {
  Connection({Connectivity? connectivity}) : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _subscription;

  final ValueNotifier<bool> online = ValueNotifier(true);

  Future<void> start() async {
    _apply(await _connectivity.checkConnectivity());
    _subscription = _connectivity.onConnectivityChanged.listen(_apply);
  }

  void _apply(List<ConnectivityResult> results) =>
      online.value = results.any((r) => r != ConnectivityResult.none);

  void reportReached() => online.value = true;
  void reportUnreachable() => online.value = false;

  Future<void> dispose() async => _subscription?.cancel();
}
