import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'package:pdfx/pdfx.dart' as pdfx;
import 'package:signature/signature.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/constants/app_colors.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/models/document_template.dart';
import '../../core/utils/error_text.dart';
import '../../data/real_estate_repository.dart';
import 'zoom_bar.dart';

/// The tenant's signing screen for leases and inspections, like the
/// business app's: shows the document (a template's PDF with its fields, or
/// an uploaded one) and the tenant signs once with a drawn signature. The
/// server stamps it onto the tenant's fields and seals the document once
/// every party has signed. Signing needs a connection.
class DocumentSigningScreen extends StatefulWidget {
  /// API path of the document link, e.g. /me/leases/{leaseId}/document.
  final String linkPath;

  /// API path to sign at, e.g. /me/leases/{leaseId}/signature.
  final String signPath;

  /// tenant, or co_tenant_{uid} for a joint tenant (who signs the tenant's fields too).
  final String signerRole;
  final String signerDisplayName;
  final ValueChanged<SubmitSignatureResult>? onSigned;

  const DocumentSigningScreen({
    super.key,
    required this.linkPath,
    required this.signPath,
    required this.signerRole,
    required this.signerDisplayName,
    this.onSigned,
  });

  @override
  State<DocumentSigningScreen> createState() => _DocumentSigningScreenState();
}

class _DocumentSigningScreenState extends State<DocumentSigningScreen> {
  bool _loading = true;
  String? _error;
  SigningDocument? _document;
  pdfx.PdfDocument? _pdfDoc;
  Uint8List? _pageImage;
  double _pageAspectRatio = 612 / 792;
  int _currentPage = 1;
  bool _consentGiven = false;
  bool _signed = false;
  bool _submitting = false;
  bool _sealed = false;

  static const double _minZoom = 1.0;
  static const double _maxZoom = 4.0;
  double _zoomScale = 1.0;
  final Map<int, Offset> _activePointers = {};
  double? _pinchStartDistance;
  double? _pinchStartZoom;

  // Raw pointer tracking (not a GestureDetector) so pinch detection never
  // competes in the gesture arena with tapping a field to sign it.
  void _onPointerDown(PointerDownEvent e) {
    _activePointers[e.pointer] = e.position;
    if (_activePointers.length == 2) {
      final pts = _activePointers.values.toList();
      _pinchStartDistance = (pts[0] - pts[1]).distance;
      _pinchStartZoom = _zoomScale;
    }
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (!_activePointers.containsKey(e.pointer)) return;
    _activePointers[e.pointer] = e.position;
    final startDistance = _pinchStartDistance;
    final startZoom = _pinchStartZoom;
    if (_activePointers.length == 2 &&
        startDistance != null &&
        startDistance > 10 &&
        startZoom != null) {
      final pts = _activePointers.values.toList();
      final newDistance = (pts[0] - pts[1]).distance;
      setState(() => _zoomScale =
          (startZoom * newDistance / startDistance).clamp(_minZoom, _maxZoom));
    }
  }

  void _onPointerUpOrCancel(PointerEvent e) {
    _activePointers.remove(e.pointer);
    if (_activePointers.length < 2) {
      _pinchStartDistance = null;
      _pinchStartZoom = null;
    }
  }

  void _setZoom(double z) =>
      setState(() => _zoomScale = z.clamp(_minZoom, _maxZoom));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _pdfDoc?.close();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final document = await RealEstateRepository.instance.document(widget.linkPath);
      final response = await http.get(Uri.parse(document.url));
      if (response.statusCode >= 400) {
        throw StateError('${response.statusCode}');
      }
      final doc = await pdfx.PdfDocument.openData(response.bodyBytes);
      if (!mounted) return;
      setState(() {
        _document = document;
        _sealed = document.sealed;
        _signed = document.signedBy.contains(widget.signerRole);
        _pdfDoc = doc;
      });
      await _renderPage(1);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = errorText(e);
        _loading = false;
      });
    }
  }

  Future<void> _renderPage(int pageNumber) async {
    final doc = _pdfDoc;
    if (doc == null) return;
    final page = await doc.getPage(pageNumber);
    final aspectRatio = page.width / page.height;
    final image = await page.render(
      width: page.width * 2,
      height: page.height * 2,
      format: pdfx.PdfPageImageFormat.png,
    );
    await page.close();
    if (!mounted) return;
    setState(() {
      _currentPage = pageNumber;
      _pageImage = image?.bytes;
      _pageAspectRatio = aspectRatio;
      _loading = false;
    });
  }

  /// The PDF page is drawn with BoxFit.contain, which letterboxes it inside
  /// [box] rather than filling it — so field percentages must be measured
  /// against this rect, not the raw layout box, or they drift whenever the
  /// surrounding UI (and therefore the box's aspect ratio) changes between
  /// the Template Designer screen and this one.
  Rect _imageRect(Size box) {
    double width = box.width;
    double height = width / _pageAspectRatio;
    if (height > box.height) {
      height = box.height;
      width = height * _pageAspectRatio;
    }
    final dx = (box.width - width) / 2;
    final dy = (box.height - height) / 2;
    return Rect.fromLTWH(dx, dy, width, height);
  }

  List<DocumentField> get _fields => _document?.fields ?? const [];

  bool _isSigned(DocumentField f) =>
      f.assignedRole == 'tenant' ? _signed : (_document?.signedBy.contains(f.assignedRole) ?? false);

  bool get _canSign => !_sealed && !_signed && !_submitting;

  Future<void> _sign() async {
    if (!_canSign) return;
    if (!_consentGiven) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('signConsentFirst'))),
      );
      return;
    }
    final pngBytes = await _showSignaturePad();
    if (pngBytes == null || !mounted) return;

    setState(() => _submitting = true);
    final messenger = ScaffoldMessenger.of(context);
    final tr = context.tr;
    try {
      final result = await RealEstateRepository.instance.sign(
        signPath: widget.signPath,
        signerName: widget.signerDisplayName,
        signaturePng: pngBytes,
      );
      if (!mounted) return;
      setState(() {
        _signed = true;
        _sealed = result.sealed;
      });
      widget.onSigned?.call(result);
      messenger.showSnackBar(SnackBar(content: Text(tr(_sealed ? 'signedAndSealed' : 'signedWaitingOthers'))));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _viewSealed() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final document = await RealEstateRepository.instance.document(widget.linkPath);
      await launchUrl(Uri.parse(document.url), mode: LaunchMode.externalApplication);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  // A regular dialog, not a bottom sheet: showModalBottomSheet's internal
  // "size listener" layout code (Flutter's own bottom_sheet.dart) hits a
  // framework-level layout assertion on this SDK build when opened from a
  // pushed route (this screen), regardless of the sheet's own content or
  // parameters. showDialog uses a completely different, simpler internal
  // path with no such machinery, so it sidesteps the bug entirely.
  Future<Uint8List?> _showSignaturePad() {
    final controller = SignatureController(
      penStrokeWidth: 3,
      penColor: Colors.black,
      exportBackgroundColor: Colors.white,
    );
    return showDialog<Uint8List>(
      context: context,
      builder: (dialogCtx) => Dialog(
        backgroundColor: Theme.of(context).colorScheme.surface,
        insetPadding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 24.h),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.r)),
        child: Padding(
          padding: EdgeInsets.all(20.r),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(context.tr('drawSignature'),
                    style: TextStyle(
                        fontSize: 17.sp, fontWeight: FontWeight.w800)),
                SizedBox(height: 12.h),
                Container(
                  height: 180.h,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: AppColors.border),
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Signature(
                      key: const Key('signature-pad'),
                      controller: controller, backgroundColor: Colors.white),
                ),
                SizedBox(height: 12.h),
                Row(
                  children: [
                    TextButton(
                      onPressed: controller.clear,
                      child: Text(context.tr('clear')),
                    ),
                    const Spacer(),
                    ElevatedButton(
                      onPressed: () async {
                        if (controller.isEmpty) return;
                        final bytes = await controller.toPngBytes();
                        if (dialogCtx.mounted) {
                          Navigator.of(dialogCtx).pop(bytes);
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        minimumSize: Size(0, 44.h),
                        padding: EdgeInsets.symmetric(horizontal: 18.w),
                        shape: const StadiumBorder(),
                      ),
                      child: Text(context.tr('useThisSignature')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pageCount = _pdfDoc?.pagesCount ?? 1;
    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        title: Text(context.tr('signDocument'),
            style: TextStyle(fontSize: 17.sp, fontWeight: FontWeight.w800)),
      ),
      bottomNavigationBar: _loading || _error != null || _sealed || _signed
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 12.h),
                child: ElevatedButton(
                  key: const Key('sign-document'),
                  onPressed: _canSign ? _sign : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: Size.fromHeight(50.h),
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                  child: Text(context.tr('signNow'),
                      style: TextStyle(fontSize: 15.sp, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
      body: Stack(
        children: [
          SafeArea(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: EdgeInsets.all(24.r),
                          child: Text(_error!, textAlign: TextAlign.center),
                        ),
                      )
                    : Column(
                        children: [
                          if (_sealed || _signed)
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.all(14.r),
                              color: AppColors.success.withValues(alpha: 0.12),
                              child: Row(
                                children: [
                                  Icon(Icons.verified_outlined,
                                      color: AppColors.success, size: 20.r),
                                  SizedBox(width: 8.w),
                                  Expanded(
                                    child: Text(
                                      context.tr(_sealed ? 'documentSealed' : 'youHaveSigned'),
                                      style: TextStyle(
                                          fontSize: 12.5.sp,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.success),
                                    ),
                                  ),
                                  if (_sealed)
                                    TextButton(
                                      onPressed: _viewSealed,
                                      child: Text(context.tr('view')),
                                    ),
                                ],
                              ),
                            )
                          else
                            CheckboxListTile(
                              key: const Key('sign-consent'),
                              value: _consentGiven,
                              onChanged: (v) =>
                                  setState(() => _consentGiven = v ?? false),
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              title: Text(
                                context.tr('signConsent'),
                                style: TextStyle(fontSize: 12.5.sp),
                              ),
                            ),
                          if (pageCount > 1)
                            SizedBox(
                              height: MediaQuery.textScalerOf(context).scale(40.h),
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                padding: EdgeInsets.symmetric(horizontal: 16.w),
                                children: [
                                  for (var p = 1; p <= pageCount; p++)
                                    Padding(
                                      padding: EdgeInsets.only(right: 8.w),
                                      child: _PageChip(
                                        page: p,
                                        selected: p == _currentPage,
                                        onTap: () => _renderPage(p),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          Expanded(
                            child: Padding(
                              padding: EdgeInsets.all(16.r),
                              child: _pageImage == null
                                  ? const Center(
                                      child: CircularProgressIndicator())
                                  : Stack(
                                      children: [
                                        LayoutBuilder(
                                          builder: (context, constraints) {
                                            final baseSize = Size(
                                                constraints.maxWidth,
                                                constraints.maxHeight);
                                            final imgRect =
                                                _imageRect(baseSize);
                                            final content = SizedBox(
                                              width: baseSize.width,
                                              height: baseSize.height,
                                              child: Stack(
                                                children: [
                                                  Positioned.fill(
                                                    child: Image.memory(
                                                        _pageImage!,
                                                        fit: BoxFit.contain),
                                                  ),
                                                  // Only signature fields are shown — a party's date and
                                                  // name fields are filled from their signature when the
                                                  // document is sealed.
                                                  if (!_sealed)
                                                    for (final f in _fields.where(
                                                        (f) =>
                                                            f.pageNumber ==
                                                                _currentPage &&
                                                            f.fieldType ==
                                                                'signature'))
                                                      Positioned(
                                                        left: imgRect.left +
                                                            imgRect.width *
                                                                f.xPercent,
                                                        top: imgRect.top +
                                                            imgRect.height *
                                                                f.yPercent,
                                                        width: imgRect.width *
                                                            f.widthPercent,
                                                        height: imgRect.height *
                                                            f.heightPercent,
                                                        child: _FieldOverlay(
                                                          isMine: f.assignedRole ==
                                                              'tenant',
                                                          isSigned: _isSigned(f),
                                                          onTap: f.assignedRole ==
                                                                      'tenant' &&
                                                                  _canSign
                                                              ? _sign
                                                              : null,
                                                        ),
                                                      ),
                                                ],
                                              ),
                                            );
                                            return Listener(
                                              onPointerDown: _onPointerDown,
                                              onPointerMove: _onPointerMove,
                                              onPointerUp: _onPointerUpOrCancel,
                                              onPointerCancel:
                                                  _onPointerUpOrCancel,
                                              child: SingleChildScrollView(
                                                scrollDirection:
                                                    Axis.horizontal,
                                                child: SingleChildScrollView(
                                                  child: SizedBox(
                                                    width: baseSize.width *
                                                        _zoomScale,
                                                    height: baseSize.height *
                                                        _zoomScale,
                                                    child: Transform.scale(
                                                      scale: _zoomScale,
                                                      alignment:
                                                          Alignment.topLeft,
                                                      child: content,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                        Positioned(
                                          right: 8.w,
                                          bottom: 8.h,
                                          child: ZoomBar(
                                            zoom: _zoomScale,
                                            minZoom: _minZoom,
                                            maxZoom: _maxZoom,
                                            onZoomIn: () =>
                                                _setZoom(_zoomScale + 0.25),
                                            onZoomOut: () =>
                                                _setZoom(_zoomScale - 0.25),
                                            onReset: () => _setZoom(1.0),
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
          ),
          if (_submitting)
            Container(
              color: Colors.black.withValues(alpha: 0.35),
              alignment: Alignment.center,
              child: Card(
                child: Padding(
                  padding: EdgeInsets.all(24.r),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      SizedBox(height: 12.h),
                      Text(context.tr('submittingSignature'),
                          style: TextStyle(fontSize: 13.sp)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PageChip extends StatelessWidget {
  final int page;
  final bool selected;
  final VoidCallback onTap;
  const _PageChip({required this.page, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 9.h),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? AppColors.primary : Theme.of(context).colorScheme.outlineVariant),
        ),
        alignment: Alignment.center,
        child: Text(
          context.tr('pageN', {'n': page}),
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _FieldOverlay extends StatelessWidget {
  final bool isMine;
  final bool isSigned;
  final VoidCallback? onTap;

  const _FieldOverlay({
    required this.isMine,
    required this.isSigned,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = isSigned
        ? AppColors.success
        : isMine
            ? AppColors.warning
            : AppColors.textMuted;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.2),
          border: Border.all(color: color, width: 1.5),
          borderRadius: BorderRadius.circular(4.r),
        ),
        alignment: Alignment.center,
        child: Text(
          context.tr(isSigned ? 'fieldSigned' : (isMine ? 'fieldTapToSign' : 'fieldAwaitingOther')),
          style: TextStyle(
            fontSize: 9.sp,
            fontWeight: FontWeight.w800,
            color: color,
          ),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
