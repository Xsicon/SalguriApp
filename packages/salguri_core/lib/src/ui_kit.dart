import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'auth/account.dart';
import 'config.dart';
import 'salguri.dart';

/// What a toast is about: its colour and icon follow.
enum ToastKind { info, success, warning, error }

/// A short message that slides in at the top of the screen, with an icon
/// and a colour for its kind, and goes by itself after a few seconds (a
/// tap closes it sooner). Only one shows at a time: a new one replaces it.
/// Used in both apps instead of plain snack bars for the results of actions.
abstract final class SalguriToast {
  static OverlayEntry? _current;
  static Timer? _timer;

  static void info(BuildContext context, String message) => show(context, message);
  static void success(BuildContext context, String message) => show(context, message, kind: ToastKind.success);
  static void warning(BuildContext context, String message) => show(context, message, kind: ToastKind.warning);
  static void error(BuildContext context, String message) => show(context, message, kind: ToastKind.error);

  static void show(BuildContext context, String message, {ToastKind kind = ToastKind.info, Duration? duration}) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    dismiss();
    late final OverlayEntry entry;
    entry = OverlayEntry(builder: (_) => _ToastView(message: message, kind: kind, onClose: () => _remove(entry)));
    _current = entry;
    overlay.insert(entry);
    _timer =
        Timer(duration ?? Duration(milliseconds: (2600 + message.length * 30).clamp(2600, 6000)), () => _remove(entry));
  }

  /// Takes the toast showing now away at once.
  static void dismiss() {
    _timer?.cancel();
    final current = _current;
    _current = null;
    if (current?.mounted ?? false) current!.remove();
  }

  static void _remove(OverlayEntry entry) {
    if (_current != entry) return;
    dismiss();
  }

  /// The colours and icon of a kind, for screens that show the same style inline.
  static (Color background, Color foreground, IconData icon) styleOf(ToastKind kind) => switch (kind) {
        ToastKind.success => (const Color(0xFF16A34A), Colors.white, Icons.check_circle_rounded),
        ToastKind.warning => (const Color(0xFFD97706), Colors.white, Icons.warning_amber_rounded),
        ToastKind.error => (const Color(0xFFDC2626), Colors.white, Icons.error_rounded),
        ToastKind.info => (const Color(0xFF1E293B), Colors.white, Icons.info_rounded),
      };
}

class _ToastView extends StatefulWidget {
  const _ToastView({required this.message, required this.kind, required this.onClose});

  final String message;
  final ToastKind kind;
  final VoidCallback onClose;

  @override
  State<_ToastView> createState() => _ToastViewState();
}

class _ToastViewState extends State<_ToastView> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..forward();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = SalguriToast.styleOf(widget.kind);
    final top = MediaQuery.paddingOf(context).top + 10;
    final curved = CurvedAnimation(parent: _anim, curve: Curves.easeOutCubic);
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: FadeTransition(
              opacity: curved,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, -0.4), end: Offset.zero).animate(curved),
                child: Material(
                  color: Colors.transparent,
                  child: Semantics(
                    liveRegion: true,
                    child: GestureDetector(
                      onTap: widget.onClose,
                      onVerticalDragEnd: (_) => widget.onClose(),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                        decoration: BoxDecoration(
                          color: bg,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 6))
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(icon, color: fg, size: 22),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(widget.message,
                                  style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
                            ),
                            Icon(Icons.close_rounded, color: fg.withValues(alpha: 0.8), size: 18),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The style every remaining snack bar in both apps uses: floating,
/// rounded and dark, so messages look the same everywhere.
SnackBarThemeData salguriSnackBarTheme() => SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF1E293B),
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, height: 1.3),
      actionTextColor: const Color(0xFF93C5FD),
      elevation: 6,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    );

/// A form field's label; a required one ends in a red asterisk.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.required = false, this.style});

  final String text;
  final bool required;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base =
        style ?? TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 14, fontWeight: FontWeight.w600);
    return Text.rich(TextSpan(children: [
      TextSpan(text: text, style: base),
      if (required)
        TextSpan(text: ' *', style: base.copyWith(color: const Color(0xFFDC2626), fontWeight: FontWeight.w700)),
    ]));
  }
}

/// Checks for form fields, with the messages supplied by each app's
/// translations. Each returns null when the value is fine.
abstract final class FieldChecks {
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  static bool isEmail(String value) => _email.hasMatch(value.trim());

  /// 8 or more characters with an upper-case letter, a lower-case letter and a number.
  static bool isStrongPassword(String value) =>
      value.length >= 8 &&
      RegExp('[A-Z]').hasMatch(value) &&
      RegExp('[a-z]').hasMatch(value) &&
      RegExp('[0-9]').hasMatch(value);

  static String? Function(String?) required(String message) => (v) => (v == null || v.trim().isEmpty) ? message : null;

  static String? Function(String?) email({required String missing, required String invalid}) =>
      (v) => (v == null || v.trim().isEmpty) ? missing : (isEmail(v) ? null : invalid);

  static String? Function(String?) password({required String missing, required String weak}) =>
      (v) => (v == null || v.isEmpty) ? missing : (isStrongPassword(v) ? null : weak);

  static String? Function(String?) sameAs(String Function() other,
          {required String missing, required String different}) =>
      (v) => (v == null || v.isEmpty) ? missing : (v == other() ? null : different);
}

/// A refresh button whose icon turns while [busy], so loading is visible.
class RefreshIconButton extends StatefulWidget {
  const RefreshIconButton({super.key, required this.onPressed, this.tooltip, this.color});

  final Future<void> Function() onPressed;
  final String? tooltip;
  final Color? color;

  @override
  State<RefreshIconButton> createState() => _RefreshIconButtonState();
}

class _RefreshIconButtonState extends State<RefreshIconButton> with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _busy = false;

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    unawaited(_spin.repeat());
    try {
      await widget.onPressed();
    } finally {
      if (mounted) {
        _spin.stop();
        _spin.reset();
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: widget.tooltip,
        onPressed: _busy ? null : _run,
        icon: RotationTransition(turns: _spin, child: Icon(Icons.refresh_rounded, color: widget.color)),
      );
}

/// Google's four-colour "G", drawn to Google's proportions (no image file
/// needed), for the Google sign-in button.
class GoogleLogo extends StatelessWidget {
  const GoogleLogo({super.key, this.size = 20});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: size, child: CustomPaint(painter: _GooglePainter()));
}

class _GooglePainter extends CustomPainter {
  static const _blue = Color(0xFF4285F4),
      _green = Color(0xFF34A853),
      _yellow = Color(0xFFFBBC05),
      _red = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final stroke = s * 0.2;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (s - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    double rad(double degrees) => degrees * 3.141592653589793 / 180;
    // Clockwise from the bar: blue (lower right), green (bottom), yellow (left), red (top).
    canvas.drawArc(rect, rad(0), rad(45), false, arc(_blue));
    canvas.drawArc(rect, rad(45), rad(90), false, arc(_green));
    canvas.drawArc(rect, rad(135), rad(90), false, arc(_yellow));
    canvas.drawArc(rect, rad(225), rad(90), false, arc(_red));
    // The bar of the G.
    canvas.drawRect(
        Rect.fromLTWH(center.dx, center.dy - stroke / 2, radius + stroke / 2, stroke), Paint()..color = _blue);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// "Continue with Google" and "Continue with Apple", styled as Google and
/// Apple ask: white with the colour G, and black with the white Apple logo.
class SocialSignInButton extends StatelessWidget {
  const SocialSignInButton.google({super.key, required this.label, required this.onPressed, this.height = 50})
      : apple = false;
  const SocialSignInButton.apple({super.key, required this.label, required this.onPressed, this.height = 50})
      : apple = true;

  final bool apple;
  final String label;
  final VoidCallback? onPressed;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Apple's button is black on light screens and white on dark ones.
    final appleBg = dark ? Colors.white : Colors.black;
    final appleFg = dark ? Colors.black : Colors.white;
    final bg = apple ? appleBg : Colors.white;
    final fg = apple ? appleFg : const Color(0xFF1F1F1F);
    // While disabled the button keeps its own colours and is only faded:
    // the default grey text would vanish on Apple's black button.
    return AnimatedOpacity(
      opacity: onPressed == null ? 0.5 : 1,
      duration: const Duration(milliseconds: 150),
      child: SizedBox(
        height: height,
        child: OutlinedButton(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            disabledBackgroundColor: bg,
            disabledForegroundColor: fg,
            side: BorderSide(color: apple ? appleBg : const Color(0xFFDADCE0)),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (apple) Icon(Icons.apple, size: 22, color: appleFg) else const GoogleLogo(size: 18),
              const SizedBox(width: 10),
              Flexible(
                // The app's own font, from its text theme.
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: (Theme.of(context).textTheme.labelLarge ?? const TextStyle())
                        .copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: fg)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The website's pages the apps open: Terms and Conditions, the Privacy
/// Policy, Help. They open inside the app (an in-app browser sheet on
/// phones) in the app's language, so the text is kept in one place.
abstract final class WebsitePages {
  static Future<bool> open(String path) async {
    final language = Salguri.isStarted ? Salguri.instance.language.value : 'en';
    final uri = Uri.parse(SalguriConfig.websiteUrl).replace(path: path, queryParameters: {'lang': language});
    if (await launchUrl(uri, mode: LaunchMode.inAppBrowserView)) return true;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<bool> terms() => open('/terms');
  static Future<bool> privacy() => open('/privacy');
}

/// A code of [length] digits (email and reset codes, the authenticator
/// app's code), shown as one box per digit. It's one field underneath, so
/// Backspace deletes the last digit, a pasted or autofilled code fills
/// every box, and the digits sit centred in their boxes. [onCompleted]
/// runs when the last digit is typed.
class CodeInput extends StatefulWidget {
  const CodeInput(
      {super.key,
      required this.controller,
      this.length = 6,
      this.onCompleted,
      this.autofocus = true,
      this.boxSize = 48,
      this.enabled = true});

  final TextEditingController controller;
  final int length;
  final ValueChanged<String>? onCompleted;
  final bool autofocus;
  final double boxSize;
  final bool enabled;

  @override
  State<CodeInput> createState() => _CodeInputState();
}

class _CodeInputState extends State<CodeInput> with SingleTickerProviderStateMixin {
  final _focus = FocusNode();

  /// The blinking cursor in the box the next digit goes into.
  late final _blink = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_changed);
    _focus.addListener(_changed);
    _focus.addListener(_blinkWhileFocused);
  }

  void _blinkWhileFocused() {
    if (_focus.hasFocus) {
      _blink.repeat();
    } else {
      _blink.stop();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    _blink.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final code = widget.controller.text;
    final size = widget.boxSize;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _focus.requestFocus(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // The real field: invisible, it takes the keyboard, Backspace, paste and autofill.
          Opacity(
            opacity: 0,
            child: SizedBox(
              height: size,
              child: TextField(
                key: const Key('code-input'),
                controller: widget.controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                enabled: widget.enabled,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: widget.length,
                showCursor: false,
                enableInteractiveSelection: false,
                inputFormatters: [_DigitsOnly()],
                decoration: const InputDecoration(counterText: '', border: InputBorder.none),
                onChanged: (v) {
                  if (v.length == widget.length) widget.onCompleted?.call(v);
                },
              ),
            ),
          ),
          IgnorePointer(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < widget.length; i++) ...[
                  if (i > 0) SizedBox(width: size * 0.18),
                  _box(context, scheme, i < code.length ? code[i] : '',
                      active: _focus.hasFocus && i == code.length.clamp(0, widget.length - 1)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(BuildContext context, ColorScheme scheme, String digit, {required bool active}) {
    final size = widget.boxSize;
    final fields = Theme.of(context).inputDecorationTheme;
    final fill = fields.filled == true ? (fields.fillColor ?? scheme.surfaceContainerLowest) : scheme.surfaceContainerLowest;
    final idle = (fields.enabledBorder is OutlineInputBorder ? (fields.enabledBorder! as OutlineInputBorder).borderSide.color : null) ??
        scheme.outlineVariant;
    final focused = fields.focusedBorder is OutlineInputBorder
        ? (fields.focusedBorder! as OutlineInputBorder).borderSide
        : BorderSide(color: scheme.primary, width: 1.5);
    final textStyle = (Theme.of(context).textTheme.titleLarge ?? const TextStyle())
        .copyWith(fontSize: size * 0.44, height: 1, fontWeight: FontWeight.w600, color: scheme.onSurface);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: size,
      height: size * 1.12,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: widget.enabled ? fill : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: active ? focused.color : idle, width: active ? focused.width : 1),
      ),
      child: digit.isNotEmpty
          ? Text(
              digit,
              textAlign: TextAlign.center,
              textHeightBehavior: const TextHeightBehavior(applyHeightToFirstAscent: false, applyHeightToLastDescent: false),
              style: textStyle,
            )
          : active
              // The cursor: on for the first half of each second, like a text field's.
              ? FadeTransition(
                  opacity: _blink.drive(TweenSequence([
                    TweenSequenceItem(tween: ConstantTween(1.0), weight: 1),
                    TweenSequenceItem(tween: ConstantTween(0.0), weight: 1),
                  ])),
                  child: Container(width: 2, height: size * 0.46, color: focused.color),
                )
              : null,
    );
  }
}

class _DigitsOnly extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    return TextEditingValue(text: digits, selection: TextSelection.collapsed(offset: digits.length));
  }
}

/// How an upload is going, in a small circle: turning while the file is
/// being prepared ([progress] null), then filling up with the percentage
/// in the middle once it's actually sending. A stop sign sits behind the
/// number: tapping the circle stops the upload ([onCancel]).
class UploadProgress extends StatelessWidget {
  const UploadProgress({super.key, this.progress, this.onCancel, this.size = 44, this.cancelLabel = 'Stop'});

  final ValueListenable<double>? progress;
  final VoidCallback? onCancel;
  final double size;
  final String cancelLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (progress == null) {
      return SizedBox.square(
          dimension: size * 0.6, child: CircularProgressIndicator(strokeWidth: 2.5, color: scheme.primary));
    }
    return Tooltip(
      message: cancelLabel,
      child: Semantics(
        button: onCancel != null,
        label: cancelLabel,
        child: InkResponse(
          key: const Key('upload-cancel'),
          onTap: onCancel,
          radius: size * 0.7,
          child: SizedBox.square(
            dimension: size,
            child: ValueListenableBuilder<double>(
              valueListenable: progress!,
              builder: (context, value, _) => Stack(
                alignment: Alignment.center,
                children: [
                  Icon(Icons.stop_rounded, size: size * 0.62, color: scheme.error.withValues(alpha: 0.16)),
                  SizedBox.square(
                    dimension: size,
                    child: CircularProgressIndicator(
                      value: value.clamp(0.0, 1.0),
                      strokeWidth: 3,
                      color: scheme.primary,
                      backgroundColor: scheme.primary.withValues(alpha: 0.12),
                    ),
                  ),
                  Text('${(value * 100).clamp(0, 100).round()}%',
                      style: TextStyle(fontSize: size * 0.24, fontWeight: FontWeight.w800, color: scheme.onSurface)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A phone number field: the country code (Somalia, +252, first) and the
/// number, kept together as one international number in [controller]
/// ("+252 61 234 5678"). Spaces and dashes are allowed while typing.
class PhoneField extends StatefulWidget {
  const PhoneField({super.key, required this.controller, this.decoration, this.validator, this.required = false});

  /// The whole international number; read it as the field's value.
  final TextEditingController controller;
  final InputDecoration? decoration;

  /// Extra checks on the whole number; the length is checked anyway when there is one.
  final String? Function(String?)? validator;
  final bool required;

  static const codes = [
    ('+252', '🇸🇴', 'Soomaaliya'),
    ('+254', '🇰🇪', 'Kenya'),
    ('+251', '🇪🇹', 'Ethiopia'),
    ('+253', '🇩🇯', 'Djibouti'),
    ('+256', '🇺🇬', 'Uganda'),
    ('+255', '🇹🇿', 'Tanzania'),
    ('+971', '🇦🇪', 'UAE'),
    ('+966', '🇸🇦', 'Saudi Arabia'),
    ('+90', '🇹🇷', 'Türkiye'),
    ('+44', '🇬🇧', 'United Kingdom'),
    ('+1', '🇺🇸', 'USA / Canada'),
  ];

  @override
  State<PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<PhoneField> {
  late String _code;
  late final TextEditingController _local;

  @override
  void initState() {
    super.initState();
    final whole = widget.controller.text.trim();
    final match = PhoneField.codes
        .map((c) => c.$1)
        .where(whole.startsWith)
        .fold<String?>(null, (a, b) => a == null || b.length > a.length ? b : a);
    _code = match ?? '+252';
    _local = TextEditingController(
        text: match == null ? whole.replaceFirst(RegExp(r'^0+'), '') : whole.substring(match.length).trim());
    _local.addListener(_sync);
  }

  @override
  void dispose() {
    _local.dispose();
    super.dispose();
  }

  void _sync() {
    final digits = _local.text.replaceAll(RegExp(r'[^0-9]'), '');
    widget.controller.text = digits.isEmpty ? '' : '$_code ${_local.text.trim()}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextFormField(
      controller: _local,
      keyboardType: TextInputType.phone,
      autofillHints: const [AutofillHints.telephoneNumberNational],
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9 \-]')),
        // Somali numbers grouped as they're typed: 61 234 5678.
        if (_code == '+252') _SomaliGroups(),
      ],
      validator: (_) {
        final digits = _local.text.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^0+'), '');
        if (digits.isEmpty) return widget.required ? (widget.validator?.call(null) ?? '') : null;
        // Somalia: 7 to 9 digits after +252 (mobiles are 9, e.g. 61 234 5678).
        final ok = _code == '+252' ? digits.length >= 7 && digits.length <= 9 : digits.length >= 6 && digits.length <= 12;
        if (!ok) return widget.validator?.call('invalid') ?? '';
        return widget.validator?.call(widget.controller.text);
      },
      decoration: (widget.decoration ?? const InputDecoration()).copyWith(
        hintText: '61 234 5678',
        prefixIcon: DropdownButtonHideUnderline(
          child: Padding(
            padding: const EdgeInsets.only(left: 10, right: 4),
            child: DropdownButton<String>(
              key: const Key('phone-country'),
              value: _code,
              isDense: true,
              borderRadius: BorderRadius.circular(12),
              items: [
                for (final c in PhoneField.codes)
                  DropdownMenuItem(
                      value: c.$1,
                      child: Text('${c.$2} ${c.$1}', style: TextStyle(fontSize: 15, color: scheme.onSurface))),
              ],
              selectedItemBuilder: (_) => [
                for (final c in PhoneField.codes)
                  Center(child: Text('${c.$2} ${c.$1}', style: TextStyle(fontSize: 15, color: scheme.onSurface))),
              ],
              onChanged: (v) {
                setState(() => _code = v ?? '+252');
                _sync();
              },
            ),
          ),
        ),
      ),
    );
  }
}

/// Somalia's cities and main towns, Mogadishu first, then A–Z.
const somaliCities = [
  'Mogadishu', 'Abudwak', 'Adado', 'Afgooye', 'Afmadow', 'Baidoa', 'Balcad', 'Barawe', 'Bardera', 'Beledhawo',
  'Beledweyne', 'Berbera', 'Borama', 'Bosaso', 'Bulo Burte', 'Burao', 'Dhusamareb', 'Dolow', 'Erigavo', 'Eyl',
  'Galdogob', 'Galkayo', 'Garbahaarey', 'Garowe', 'Hargeisa', 'Haradheere', 'Hobyo', 'Hudur', 'Jamame', 'Jilib',
  'Jowhar', 'Kismayo', 'Las Anod', 'Luuq', 'Marka', 'Qardho', 'Wajid', 'Wanlaweyn',
];

/// Mogadishu's districts, A–Z.
const mogadishuDistricts = [
  'Abdiaziz', 'Bondhere', 'Daynile', 'Dharkenley', 'Garasbaley', 'Gubadley', 'Hamar Jajab', 'Hamar Weyne', 'Heliwa',
  'Hodan', 'Howlwadaag', 'Kaaraan', 'Kaxda', 'Shangani', 'Shibis', 'Waberi', 'Wadajir', 'Wardhigley', 'Yaqshid',
];

/// A field you pick from a list instead of typing: tap, then choose in a
/// sheet with a search box (on a computer the same sheet opens). The
/// choice is kept in [controller], so it works like a text field.
class PickField extends StatefulWidget {
  const PickField({
    super.key,
    required this.controller,
    required this.options,
    required this.title,
    required this.searchHint,
    this.decoration,
    this.validator,
    this.onChanged,
  });

  final TextEditingController controller;
  final List<String> options;

  /// The sheet's heading, e.g. "City".
  final String title;
  final String searchHint;
  final InputDecoration? decoration;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onChanged;

  @override
  State<PickField> createState() => _PickFieldState();
}

class _PickFieldState extends State<PickField> {
  Future<void> _open(FormFieldState<String> field) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => _PickSheet(options: widget.options, selected: widget.controller.text, title: widget.title, searchHint: widget.searchHint),
    );
    if (picked == null) return;
    widget.controller.text = picked;
    field.didChange(picked);
    widget.onChanged?.call(picked);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FormField<String>(
      initialValue: widget.controller.text,
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (field) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _open(field),
        child: InputDecorator(
          isEmpty: widget.controller.text.isEmpty,
          decoration: (widget.decoration ?? const InputDecoration()).copyWith(
            errorText: field.errorText,
            suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
          child: Text(widget.controller.text, style: TextStyle(fontSize: 15, color: scheme.onSurface)),
        ),
      ),
    );
  }
}

class _PickSheet extends StatefulWidget {
  const _PickSheet({required this.options, required this.selected, required this.title, required this.searchHint});

  final List<String> options;
  final String selected;
  final String title;
  final String searchHint;

  @override
  State<_PickSheet> createState() => _PickSheetState();
}

class _PickSheetState extends State<_PickSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = _query.trim().toLowerCase();
    final shown = [for (final o in widget.options) if (q.isEmpty || o.toLowerCase().contains(q)) o];
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(widget.title, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: scheme.onSurface)),
            ),
            if (widget.options.length > 8)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(hintText: widget.searchHint, prefixIcon: const Icon(Icons.search), isDense: true),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  for (final o in shown)
                    ListTile(
                      title: Text(o, style: TextStyle(fontWeight: o == widget.selected ? FontWeight.w700 : FontWeight.w400)),
                      trailing: o == widget.selected ? Icon(Icons.check_rounded, color: scheme.primary) : null,
                      onTap: () => Navigator.of(context).pop(o),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Groups a Somali number as it is typed: "612345678" → "61 234 5678".
class _SomaliGroups extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final clipped = digits.length > 10 ? digits.substring(0, 10) : digits;
    final b = StringBuffer();
    for (var i = 0; i < clipped.length; i++) {
      if (i == 2 || i == 5) b.write(' ');
      b.write(clipped[i]);
    }
    final text = b.toString();
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

// ── Closing an account or a business ──

/// The confirm dialog for deactivating or deleting an account or a
/// business: a red border and warning icon, the [body] (scrollable when
/// long), a red [confirmLabel] button and a safe outlined [cancelLabel]
/// one. At most 480 wide (centred on desktop). True when confirmed.
Future<bool> showClosingDialog(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required String cancelLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => _ClosingDialog(title: title, body: body, confirmLabel: confirmLabel, cancelLabel: cancelLabel),
  );
  return confirmed ?? false;
}

class _ClosingDialog extends StatelessWidget {
  const _ClosingDialog({required this.title, required this.body, required this.confirmLabel, required this.cancelLabel});

  final String title;
  final String body;
  final String confirmLabel;
  final String cancelLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final red = theme.colorScheme.error;
    final radius = BorderRadius.circular(16);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: red, width: 2)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: red.withValues(alpha: 0.12), shape: BoxShape.circle),
                  child: Icon(Icons.warning_amber_rounded, color: red),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700))),
              ]),
              const SizedBox(height: 14),
              Flexible(
                child: SingleChildScrollView(
                  child: Text(body, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45)),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: red,
                  foregroundColor: theme.colorScheme.onError,
                  minimumSize: const Size.fromHeight(46),
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(confirmLabel),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(cancelLabel),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Warnings from the Salguri team ──

/// The colours of a warning by level: 1 amber, 2 orange, 3 red.
Color warningColor(int level) => switch (level) {
      <= 1 => const Color(0xFFD97706),
      2 => const Color(0xFFEA580C),
      _ => const Color(0xFFDC2626),
    };

/// A small "Warning" badge on a person, business, listing, post or chat
/// with an active warning; nothing when [warning] is null or has ended.
/// The app passes the translated [label] ("Warning" / "Digniin") and
/// [tooltip] ("Until" and the date).
class WarningBadge extends StatelessWidget {
  const WarningBadge({super.key, required this.warning, this.compact = false, this.label = 'Warning', this.tooltip});

  final AccountWarning? warning;

  /// Just the icon (tight rows: chat headers, map pins, small cards).
  final bool compact;
  final String label;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final w = warning;
    if (w == null || !w.isActive) return const SizedBox.shrink();
    final color = warningColor(w.level);
    final badge = Container(
      padding: compact ? const EdgeInsets.all(3) : const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.warning_amber_rounded, size: compact ? 13 : 14, color: color),
        if (!compact) ...[
          const SizedBox(width: 4),
          Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700, height: 1.1)),
        ],
      ]),
    );
    final hint = tooltip;
    return Semantics(
      label: hint == null ? label : '$label. $hint',
      child: hint == null ? badge : Tooltip(message: hint, child: badge),
    );
  }
}

/// A full-width banner for the signed-in person's own active warning (or
/// their business's), above the content; [onTap] opens My warnings.
/// Nothing when [warning] is null or has ended.
class WarningBanner extends StatelessWidget {
  const WarningBanner({super.key, required this.warning, required this.title, required this.body, this.onTap});

  final AccountWarning? warning;
  final String title;
  final String body;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final w = warning;
    if (w == null || !w.isActive) return const SizedBox.shrink();
    final color = warningColor(w.level);
    final theme = Theme.of(context);
    return Material(
      color: color.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.warning_amber_rounded, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: color)),
                const SizedBox(height: 2),
                Text(body, style: theme.textTheme.bodySmall?.copyWith(height: 1.35)),
              ]),
            ),
            if (onTap != null) Icon(Icons.chevron_right_rounded, color: color),
          ]),
        ),
      ),
    );
  }
}
