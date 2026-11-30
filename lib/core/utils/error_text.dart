import 'package:salguri_core/salguri_core.dart';

/// What to tell the person when something failed. The server's message is
/// already in their language; anything else gets the general text.
String errorText(Object error) => switch (error) {
      ApiError(:final message) when message.isNotEmpty => message,
      _ => CoreStrings.of(Salguri.instance.language.value).somethingWentWrong,
    };
