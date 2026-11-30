/// The few texts the core shows itself, before or without a server answer
/// (everything the server says comes already in the person's language).
class CoreStrings {
  const CoreStrings._({
    required this.offline,
    required this.serverUnreachable,
    required this.mfaCodeWrong,
    required this.signInFailed,
    required this.wrongPassword,
    required this.tooManyAttempts,
    required this.somethingWentWrong,
    required this.weakPassword,
    required this.savedForLater,
    required this.offlineTryWhenConnected,
    required this.signedOutEverywhere,
    required this.accountSuspended,
    required this.accountDeleted,
    required this.loadingSalguri,
  });

  final String offline;
  final String serverUnreachable;
  final String mfaCodeWrong;
  final String signInFailed;
  final String wrongPassword;
  final String tooManyAttempts;
  final String somethingWentWrong;
  final String weakPassword;

  /// An action taken offline: kept on the phone and sent once back online.
  final String savedForLater;

  /// An action that can't wait for the connection (closing the account).
  final String offlineTryWhenConnected;

  /// The server ended every session (SESSION_REVOKED), shown on the sign-in screen.
  final String signedOutEverywhere;

  /// Signed out because the Salguri team suspended the account.
  final String accountSuspended;

  /// Signed out because the account was deleted.
  final String accountDeleted;

  /// Under the branded loader while a page or the app is loading.
  final String loadingSalguri;

  static const _en = CoreStrings._(
    offline: "You're offline. Check your connection and try again.",
    serverUnreachable: "Salguri can't be reached right now. Please try again in a moment.",
    mfaCodeWrong: "That code isn't right. Enter the current 6-digit code from your authenticator app.",
    signInFailed: "Couldn't sign in. Please try again.",
    wrongPassword: 'The email or password is not correct.',
    tooManyAttempts: 'Too many attempts. Please wait a few minutes and try again.',
    somethingWentWrong: 'Something went wrong. Please try again.',
    weakPassword: 'Use at least 8 characters, with a letter and a number.',
    savedForLater: "Saved on this phone. It will be sent as soon as you're back online.",
    offlineTryWhenConnected: "You're offline. Try again when you're connected.",
    signedOutEverywhere: 'You were signed out on all devices. Sign in again to continue.',
    accountSuspended: 'Your account has been suspended by the Salguri team. Contact Salguri support if you think this is a mistake.',
    accountDeleted: 'This account has been deleted and can no longer be used.',
    loadingSalguri: 'Loading Salguri',
  );

  static const _so = CoreStrings._(
    offline: 'Internet kuma xirnid. Hubi xiriirkaaga oo isku day mar kale.',
    serverUnreachable: 'Salguri hadda lama gaari karo. Fadlan dib u isku day daqiiqad kadib.',
    mfaCodeWrong: 'Koodhkaasi sax maaha. Geli koodhka 6-da god ah ee hadda ku jira app-ka xaqiijinta.',
    signInFailed: 'Lama soo gali karin. Fadlan isku day mar kale.',
    wrongPassword: 'Iimaylka ama furaha sirta ah sax maaha.',
    tooManyAttempts: 'Isku day badan. Fadlan sug dhowr daqiiqo kadibna isku day.',
    somethingWentWrong: 'Wax baa khaldamay. Fadlan isku day mar kale.',
    weakPassword: 'Isticmaal ugu yaraan 8 xaraf, oo leh xaraf iyo nambar.',
    savedForLater: 'Waxaa lagu kaydiyay taleefankan. Waa la diri doonaa isla marka aad internetka ku soo laabato.',
    offlineTryWhenConnected: 'Internet kuma xirnid. Isku day mar kale marka aad xiriir yeelato.',
    signedOutEverywhere: 'Waxaa lagaa saaray dhammaan qalabkaaga. Mar kale soo gal si aad u sii wadato.',
    accountSuspended: 'Koontadaada waxaa hakiyay kooxda Salguri. La xiriir taageerada Salguri haddii aad u malaynayso inay tahay qalad.',
    accountDeleted: 'Koontadan waa la tirtiray, mar dambena lama isticmaali karo.',
    loadingSalguri: 'Salguri waa la furayaa',
  );

  static CoreStrings of(String language) => language == 'so' ? _so : _en;
}
