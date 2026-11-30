/// What the Salguri customer and business apps share: configuration,
/// Firebase start-up, the API client, signing in (with the authenticator
/// app), and working offline.
library;

export 'src/api/api_client.dart';
export 'src/api/api_error.dart';
export 'src/api/page.dart';
export 'src/auth/account.dart';
export 'src/auth/auth_service.dart';
export 'src/chat.dart';
export 'src/config.dart';
export 'src/dates.dart';
export 'src/device.dart' show DeviceIdentity, randomId;
export 'src/offline/connection.dart';
export 'src/offline/offline_cache.dart';
export 'src/offline/outbox.dart';
export 'src/offline/store.dart';
export 'src/salguri.dart';
export 'src/strings.dart';
export 'src/app_shell.dart';
export 'src/salguri_loader.dart';
export 'src/skeleton.dart';
export 'src/system_bars.dart';
export 'src/ui_kit.dart';
export 'src/support.dart';
export 'src/support_screens.dart';
export 'src/uploads.dart';
