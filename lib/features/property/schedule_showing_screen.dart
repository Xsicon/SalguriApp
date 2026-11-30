import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/models/property.dart';
import '../../core/l10n/app_localizations.dart';
import '../../core/utils/error_text.dart';
import '../../data/real_estate_repository.dart';
import 'package:salguri_core/salguri_core.dart' show ApiError;

class ScheduleShowingScreen extends StatefulWidget {
  final Property property;

  const ScheduleShowingScreen({super.key, required this.property});

  @override
  State<ScheduleShowingScreen> createState() => _ScheduleShowingScreenState();
}

class _ScheduleShowingScreenState extends State<ScheduleShowingScreen> {
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime? _selectedDate;

  /// 24-hour, as the API takes it ("10:30").
  String? _selectedTime;
  int _numberOfPeople = 2;
  final TextEditingController _notesController = TextEditingController();
  String _confirmBy = 'app';

  /// The business's free slots, when it has set viewing hours.
  ViewingSlots? _slots;
  bool _sending = false;

  Property get p => widget.property;

  /// Times offered when the business hasn't set viewing hours.
  static const List<String> _defaultTimes = ['09:00', '10:00', '11:00', '14:00', '15:00', '16:00', '17:00'];

  /// How the agent confirms: in the app, by phone or by email (no SMS).
  static const List<String> _confirmOptions = ['app', 'phone', 'email'];

  @override
  void initState() {
    super.initState();
    _loadSlots();
  }

  Future<void> _loadSlots() async {
    try {
      final slots = await RealEstateRepository.instance.viewingSlots(p.id);
      if (mounted) setState(() => _slots = slots);
    } catch (_) {
      // Offline or not offered: any day and time can still be asked for.
    }
  }

  bool _isPast(DateTime day) {
    final now = DateTime.now();
    return day.isBefore(DateTime(now.year, now.month, now.day));
  }

  /// A day can be picked when it isn't past and, with viewing hours set, has a free slot.
  bool _canPick(DateTime day) {
    if (_isPast(day)) return false;
    final slots = _slots;
    return slots == null || !slots.usesSlots || slots.timesOn(day).isNotEmpty;
  }

  List<String> get _times {
    final slots = _slots;
    final day = _selectedDate;
    if (slots != null && slots.usesSlots) return day == null ? const [] : slots.timesOn(day);
    return _defaultTimes;
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: cs.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: cs.surface,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, size: 20.r, color: cs.onSurface),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          context.tr('scheduleShowing'),
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 17.sp,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 20.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildPropertyCard(cs),
                  SizedBox(height: 24.h),
                  _buildCalendarSection(cs),
                  SizedBox(height: 24.h),
                  _buildTimeSection(cs),
                  SizedBox(height: 24.h),
                  _buildPeopleSection(cs),
                  SizedBox(height: 24.h),
                  _buildNotesSection(cs),
                  SizedBox(height: 24.h),
                  _buildConfirmBySection(cs),
                  SizedBox(height: 100.h),
                ],
              ),
            ),
          ),
          _buildBottomButton(cs),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Property Info Card
  // ---------------------------------------------------------------------------

  Widget _buildPropertyCard(ColorScheme cs) {
    return Container(
      padding: EdgeInsets.all(16.r),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          // Property image thumbnail
          Container(
            width: 60.w,
            height: 60.h,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(10.r),
            ),
            clipBehavior: Clip.antiAlias,
            child: p.images.isNotEmpty
                ? Image(image: CachedNetworkImageProvider(p.images.first),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => Center(
                      child: Icon(Icons.home_outlined, color: cs.outline, size: 28.r),
                    ),
                  )
                : Center(
                    child: Icon(Icons.home_outlined, color: cs.outline, size: 28.r),
                  ),
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.location,
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 15.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  p.price,
                  style: TextStyle(
                    color: AppColors.primary,
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          // Agent avatar
          Container(
            width: 40.w,
            height: 40.h,
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                p.agent?.initials ?? '?',
                style: TextStyle(
                  color: AppColors.primary,
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Calendar Section
  // ---------------------------------------------------------------------------

  Widget _buildCalendarSection(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('selectDate'),
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        SizedBox(height: 12.h),
        Container(
          padding: EdgeInsets.all(16.r),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(14.r),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Column(
            children: [
              _buildCalendarHeader(cs),
              SizedBox(height: 16.h),
              _buildCalendarWeekDays(cs),
              SizedBox(height: 8.h),
              _buildCalendarDays(cs),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCalendarHeader(ColorScheme cs) {
    final monthLabel = DateFormat('MMMM yyyy').format(_focusedMonth);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GestureDetector(
          onTap: () {
            setState(() {
              _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1);
            });
          },
          child: Container(
            width: 32.w,
            height: 32.h,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8.r),
            ),
            child: Icon(Icons.chevron_left, color: cs.onSurfaceVariant, size: 20.r),
          ),
        ),
        Text(
          monthLabel,
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 16.sp,
            fontWeight: FontWeight.w700,
          ),
        ),
        GestureDetector(
          onTap: () {
            setState(() {
              _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1);
            });
          },
          child: Container(
            width: 32.w,
            height: 32.h,
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8.r),
            ),
            child: Icon(Icons.chevron_right, color: cs.onSurfaceVariant, size: 20.r),
          ),
        ),
      ],
    );
  }

  Widget _buildCalendarWeekDays(ColorScheme cs) {
    // Monday first, named in the app's language (1 January 2024 was a Monday).
    final days = [for (var i = 0; i < 7; i++) DateFormat.E().format(DateTime(2024, 1, 1 + i)).substring(0, 2)];
    return Row(
      children: days
          .map(
            (d) => Expanded(
              child: Center(
                child: Text(
                  d,
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildCalendarDays(ColorScheme cs) {
    final year = _focusedMonth.year;
    final month = _focusedMonth.month;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    // Monday = 1, Sunday = 7 in DateTime.weekday
    final firstWeekday = DateTime(year, month, 1).weekday; // 1=Mon ... 7=Sun
    final offset = firstWeekday - 1; // number of blank cells before day 1

    final totalCells = offset + daysInMonth;
    final rows = (totalCells / 7).ceil();

    return Column(
      children: List.generate(rows, (row) {
        return Padding(
          padding: EdgeInsets.only(bottom: 4.h),
          child: Row(
            children: List.generate(7, (col) {
              final index = row * 7 + col;
              final day = index - offset + 1;

              if (day < 1 || day > daysInMonth) {
                return Expanded(child: SizedBox(height: 40.h));
              }

              final date = DateTime(year, month, day);
              final isSelected = _selectedDate != null &&
                  _selectedDate!.year == date.year &&
                  _selectedDate!.month == date.month &&
                  _selectedDate!.day == date.day;
              final isToday = DateTime.now().year == date.year &&
                  DateTime.now().month == date.month &&
                  DateTime.now().day == date.day;
              final pickable = _canPick(date);

              return Expanded(
                child: GestureDetector(
                  onTap: pickable
                      ? () => setState(() {
                            _selectedDate = date;
                            if (!_times.contains(_selectedTime)) _selectedTime = null;
                          })
                      : null,
                  child: Container(
                    height: 40.h,
                    margin: EdgeInsets.all(2.r),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary
                          : isToday
                              ? AppColors.primary.withValues(alpha: 0.1)
                              : Colors.transparent,
                      borderRadius: BorderRadius.circular(10.r),
                    ),
                    child: Center(
                      child: Text(
                        '$day',
                        style: TextStyle(
                          color: isSelected
                              ? Colors.white
                              : !pickable
                                  ? cs.outlineVariant
                                  : isToday
                                      ? AppColors.primary
                                      : cs.onSurface,
                          fontSize: 14.sp,
                          fontWeight: isSelected || isToday
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }

  // ---------------------------------------------------------------------------
  // Time Selection
  // ---------------------------------------------------------------------------

  Widget _buildTimeSection(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('selectTime'),
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        SizedBox(height: 12.h),
        Wrap(
          spacing: 10.w,
          runSpacing: 10.h,
          children: _times.map((time) {
            final isSelected = _selectedTime == time;
            return GestureDetector(
              onTap: () => setState(() => _selectedTime = time),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 12.h),
                decoration: BoxDecoration(
                  color: isSelected ? AppColors.primary : cs.surface,
                  borderRadius: BorderRadius.circular(12.r),
                  border: Border.all(
                    color: isSelected ? AppColors.primary : cs.outlineVariant,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Text(
                  RealEstateRepository.displayTime(time),
                  style: TextStyle(
                    color: isSelected ? Colors.white : cs.onSurface,
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
        if (_slots?.usesSlots == true && _selectedDate == null)
          Padding(
            padding: EdgeInsets.only(top: 4.h),
            child: Text(context.tr('pickDayForTimes'), style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.sp)),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Number of People
  // ---------------------------------------------------------------------------

  Widget _buildPeopleSection(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('numberOfPeople'),
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        SizedBox(height: 12.h),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                context.tr(_numberOfPeople == 1 ? 'onePerson' : 'peopleCount', {'count': _numberOfPeople}),
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Row(
                children: [
                  _buildCounterButton(
                    icon: Icons.remove,
                    onTap: _numberOfPeople > 1
                        ? () => setState(() => _numberOfPeople--)
                        : null,
                    cs: cs,
                  ),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                    child: Text(
                      '$_numberOfPeople',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 18.sp,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _buildCounterButton(
                    icon: Icons.add,
                    onTap: _numberOfPeople < 10
                        ? () => setState(() => _numberOfPeople++)
                        : null,
                    cs: cs,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCounterButton({
    required IconData icon,
    required VoidCallback? onTap,
    required ColorScheme cs,
  }) {
    final isEnabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36.w,
        height: 36.h,
        decoration: BoxDecoration(
          color: isEnabled
              ? AppColors.primary.withValues(alpha: 0.1)
              : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10.r),
        ),
        child: Icon(
          icon,
          color: isEnabled ? AppColors.primary : cs.onSurfaceVariant,
          size: 20.r,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Additional Notes
  // ---------------------------------------------------------------------------

  Widget _buildNotesSection(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('additionalNotes'),
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        SizedBox(height: 12.h),
        Container(
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: TextField(
            controller: _notesController,
            maxLines: 4,
            style: TextStyle(color: cs.onSurface, fontSize: 14.sp),
            decoration: InputDecoration(
              hintText: context.tr('specialRequirements'),
              hintStyle: TextStyle(color: cs.onSurfaceVariant, fontSize: 14.sp),
              contentPadding: EdgeInsets.all(16.r),
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Confirm By
  // ---------------------------------------------------------------------------

  Widget _buildConfirmBySection(ColorScheme cs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('confirmBy'),
          style: TextStyle(
            color: cs.onSurfaceVariant,
            fontSize: 12.sp,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        SizedBox(height: 12.h),
        Row(
          children: _confirmOptions.map((option) {
            final isSelected = _confirmBy == option;
            return Padding(
              padding: EdgeInsets.only(right: 10.w),
              child: GestureDetector(
                onTap: () => setState(() => _confirmBy = option),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 10.h),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary.withValues(alpha: 0.1)
                        : cs.surface,
                    borderRadius: BorderRadius.circular(20.r),
                    border: Border.all(
                      color: isSelected ? AppColors.primary : cs.outlineVariant,
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isSelected) ...[
                        Icon(Icons.check, color: AppColors.primary, size: 16.r),
                        SizedBox(width: 6.w),
                      ],
                      Text(
                        context.tr('confirmBy_$option'),
                        style: TextStyle(
                          color: isSelected ? AppColors.primary : cs.onSurface,
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom Button
  // ---------------------------------------------------------------------------

  Widget _buildBottomButton(ColorScheme cs) {
    final isValid = _selectedDate != null && _selectedTime != null;
    return Container(
      padding: EdgeInsets.fromLTRB(
        20.w,
        16.h,
        20.w,
        MediaQuery.of(context).padding.bottom + 16.h,
      ),
      decoration: BoxDecoration(
        color: cs.surface,
        boxShadow: [
          BoxShadow(
            color: cs.shadow.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: isValid && !_sending
              ? () => _submitShowing()
              : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            disabledBackgroundColor: cs.surfaceContainerHighest,
            foregroundColor: Colors.white,
            disabledForegroundColor: cs.onSurfaceVariant,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12.r),
            ),
            padding: EdgeInsets.symmetric(vertical: 16.h),
            elevation: 0,
            textStyle: GoogleFonts.poppins(
              fontSize: 14.sp,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          child: Text(context.tr('requestShowing')),
        ),
      ),
    );
  }

  Future<void> _submitShowing() async {
    final cs = Theme.of(context).colorScheme;
    final dateLabel = DateFormat('EEEE, MMMM d, yyyy').format(_selectedDate!);

    setState(() => _sending = true);
    try {
      await RealEstateRepository.instance.requestViewing(
        listingId: p.id,
        date: _selectedDate!,
        time: _selectedTime!,
        people: _numberOfPeople,
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
        contactMethod: _confirmBy,
      );
      if (!mounted) return;
      setState(() => _sending = false);

      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
          title: Row(
            children: [
              Container(
                width: 40.w,
                height: 40.h,
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.check_circle, color: Colors.green, size: 24.r),
              ),
              SizedBox(width: 12.w),
              Text(
                context.tr('requestSent'),
                style: TextStyle(fontSize: 18.sp, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          content: Text(
            context.tr('showingRequested', {
              'date': dateLabel,
              'time': RealEstateRepository.displayTime(_selectedTime!),
              'agent': p.agent?.name ?? p.businessName ?? context.tr('theAgent'),
              'via': context.tr('confirmBy_$_confirmBy'),
            }),
            style: TextStyle(
              color: cs.onSurfaceVariant,
              fontSize: 14.sp,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).pop();
              },
              child: Text(
                context.tr('ok'),
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      // A slot taken meanwhile: show the free ones again.
      if (e is ApiError && e.code == 'SLOT_UNAVAILABLE') {
        setState(() => _selectedTime = null);
        _loadSlots();
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorText(e)), backgroundColor: Colors.red),
      );
    }
  }
}
