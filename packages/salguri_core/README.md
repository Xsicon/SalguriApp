# salguri_core

What the Salguri customer app and business app share, so it is written and
tested once:

- **Configuration** (`SalguriConfig`): the API address and Firebase project,
  set at build time with `--dart-define`. `USE_EMULATORS=true` runs against
  the local emulators and API (`backend/run-local.ps1`).
- **API client** (`ApiClient`): `/api/v1` calls with the sign-in token and
  the headers the backend expects, snake_case JSON, cursor paging, and every
  failure as an `ApiError` whose message is already in the person's language.
- **Signing in** (`AuthService`): email and password with the emailed
  confirmation code, Google and Apple, the forgotten-password steps, and the
  authenticator app (required in the business app).
- **Offline** (`OfflineCache`, `Outbox`, `Connection`): the last copy of
  each screen's data, and actions queued while offline that are sent once,
  in order, with their own Idempotency-Key, after a restart too.

Each app calls `Salguri.start(AppKind.customer)` (or `.business`) in `main()`.

Tests: `flutter test` here; on a phone, the apps' `integration_test` folders
run against the local backend.
