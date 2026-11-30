import 'dart:typed_data';

import 'package:salguri_core/salguri_core.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The customer's own account (name, phone, photo) and their chats with
/// Salguri's support team, on the new API. Changes go through the outbox:
/// sent now when online, otherwise kept on the phone and sent later (the
/// call then throws an ApiError that isQueued, saying so). A photo is
/// uploaded first, into avatars/{uid}/.
class AccountRepository {
  AccountRepository._();
  static final AccountRepository instance = AccountRepository._();

  Salguri get _salguri => Salguri.instance;

  Account? get me => _salguri.account;

  /// Changes the name, phone or photo (`PATCH /me`).
  Future<void> update({String? fullName, String? phone, Uint8List? photo, String photoExtension = 'jpg'}) async {
    final uid = me?.uid ?? (throw StateError('Not signed in'));
    final result = await _salguri.outbox.run(
      method: 'PATCH',
      path: '/me',
      body: {'full_name': ?fullName?.trim(), 'phone': ?phone?.trim()},
      kind: 'account',
      label: fullName ?? '',
      file: photo == null
          ? null
          : OutboxFile(
              folder: 'avatars/$uid',
              extension: photoExtension,
              contentType: FileUploads.contentTypeFor(photoExtension),
              field: 'avatar_url'),
      fileBytes: photo,
    );
    await _salguri.auth.accountChanged(Account.fromJson(result as Map<String, dynamic>));
  }

  String get _prefsKey => 'salguri.property_types.${me?.uid ?? ''}';

  /// The kinds of property the customer said they look for. Kept on this
  /// phone only (to put matching listings first); the API has no field for it.
  Future<Set<String>> propertyTypes() async => {...?(await SharedPreferences.getInstance()).getStringList(_prefsKey)};

  Future<void> setPropertyTypes(Set<String> types) async =>
      (await SharedPreferences.getInstance()).setStringList(_prefsKey, types.toList());

}
