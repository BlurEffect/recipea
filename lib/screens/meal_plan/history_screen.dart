import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../models/meal_plan.dart';
import '../../models/recipe.dart';
import '../../providers/meal_plan_providers.dart';
import '../../providers/recipe_providers.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../widgets/empty_state.dart';

class MealPlanHistoryScreen extends ConsumerWidget {
  const MealPlanHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).languageCode;
    final history = ref.watch(mealPlanHistoryProvider);
    final allRecipes = ref.watch(recipeListProvider);
    final recipeMap = {for (final r in allRecipes) r.id: r};

    // Build a date-keyed map (yyyy-MM-dd) for O(1) day lookups.
    // History list is newest-first, so map key order is newest-first.
    final historyMap = <String, List<MealSlot>>{};
    for (final (date, slots) in history) {
      historyMap[_dateKey(date)] = slots;
    }

    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: Text(l.mealPlanHistoryTitle)),
      body: history.isEmpty
          ? EmptyState(
              icon: Icons.history_outlined,
              message: l.mealPlanHistoryEmpty,
            )
          : _CalendarHistoryView(
              historyMap: historyMap,
              recipeMap: recipeMap,
              locale: locale,
            ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

String _dateKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _mondayOf(DateTime d) => d.subtract(Duration(days: d.weekday - 1));

// ── Calendar + day-detail view ────────────────────────────────────────────────

class _CalendarHistoryView extends StatefulWidget {
  final Map<String, List<MealSlot>> historyMap;
  final Map<String, Recipe> recipeMap;
  final String locale;

  const _CalendarHistoryView({
    required this.historyMap,
    required this.recipeMap,
    required this.locale,
  });

  @override
  State<_CalendarHistoryView> createState() => _CalendarHistoryViewState();
}

class _CalendarHistoryViewState extends State<_CalendarHistoryView> {
  late DateTime _selectedDate;
  late DateTime _weekStart;

  @override
  void initState() {
    super.initState();
    // Start on the most recent day that has history.
    final firstKey = widget.historyMap.keys.first;
    final parts = firstKey.split('-');
    _selectedDate = DateTime(
        int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
    _weekStart = _mondayOf(_selectedDate);
  }

  bool get _canGoForward {
    final today = DateTime.now();
    final todayMidnight = DateTime(today.year, today.month, today.day);
    // Allow forward only if the next week's Monday is not after today.
    return !_weekStart.add(const Duration(days: 7)).isAfter(todayMidnight);
  }

  void _prevWeek() =>
      setState(() => _weekStart = _weekStart.subtract(const Duration(days: 7)));

  void _nextWeek() {
    if (_canGoForward) {
      setState(() => _weekStart = _weekStart.add(const Duration(days: 7)));
    }
  }

  void _showMonthYearPicker() {
    int pickerYear = _weekStart.year;
    final monthsWithData = widget.historyMap.keys
        .map((k) => k.substring(0, 7))
        .toSet();
    final today = DateTime.now();

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final colors = AppColors.of(context);
          final canGoNextYear =
              pickerYear < today.year;
          return AlertDialog(
            contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Year navigation
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setLocal(() => pickerYear--),
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 40, minHeight: 40),
                    ),
                    Text(
                      '$pickerYear',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.chevron_right,
                        color: canGoNextYear ? null : colors.divider,
                      ),
                      onPressed: canGoNextYear
                          ? () => setLocal(() => pickerYear++)
                          : null,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 40, minHeight: 40),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                // Month grid — 4 rows × 3 columns (avoids GridView inside dialog)
                ...List.generate(4, (row) {
                  return Padding(
                    padding: EdgeInsets.only(bottom: row < 3 ? 4.0 : 0),
                    child: Row(
                      children: List.generate(3, (col) {
                        final m = row * 3 + col + 1;
                        final isFuture = DateTime(pickerYear, m)
                            .isAfter(DateTime(today.year, today.month));
                        final monthKey =
                            '$pickerYear-${m.toString().padLeft(2, '0')}';
                        final hasData = monthsWithData.contains(monthKey);
                        final isSelected = pickerYear == _weekStart.year &&
                            m == _weekStart.month;
                        final label = DateFormat.MMM(widget.locale)
                            .format(DateTime(pickerYear, m));

                        return Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(left: col > 0 ? 4.0 : 0),
                            child: GestureDetector(
                              onTap: isFuture
                                  ? null
                                  : () {
                                      Navigator.pop(ctx);
                                      setState(() {
                                        final target = DateTime(pickerYear, m, 1);
                                        _weekStart = _mondayOf(target);
                                        _selectedDate = target;
                                      });
                                    },
                              child: Container(
                                height: 36,
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? colors.primary
                                      : hasData
                                          ? colors.primary.withValues(alpha: 0.08)
                                          : Colors.transparent,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.button),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  label,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isSelected || hasData
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                    color: isFuture
                                        ? colors.divider
                                        : isSelected
                                            ? Colors.white
                                            : hasData
                                                ? colors.primary
                                                : colors.textSecondary,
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
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);
    final slots = widget.historyMap[_dateKey(_selectedDate)];

    return Column(
      children: [
        // ── Week strip ──────────────────────────────────────────────────────
        Container(
          color: colors.surface,
          padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Month/year label — tappable to open picker
              GestureDetector(
                onTap: _showMonthYearPicker,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        DateFormat.yMMMM(widget.locale).format(_weekStart),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(Icons.arrow_drop_down,
                          size: 18, color: colors.textSecondary),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              // Day columns with prev/next arrows
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left, size: 20),
                    onPressed: _prevWeek,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 44),
                  ),
                  Expanded(
                    child: Row(
                      children: List.generate(7, (i) {
                        final day = _weekStart.add(Duration(days: i));
                        final key = _dateKey(day);
                        final isSelected = key == _dateKey(_selectedDate);
                        final hasHistory = widget.historyMap.containsKey(key);
                        final dayInitial = DateFormat.E(widget.locale)
                            .format(day)
                            .substring(0, 1)
                            .toUpperCase();

                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => setState(() => _selectedDate = day),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  dayInitial,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: isSelected
                                        ? colors.primary
                                        : colors.textSecondary,
                                    fontWeight: isSelected
                                        ? FontWeight.w600
                                        : FontWeight.normal,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: isSelected
                                      ? BoxDecoration(
                                          color: colors.primary,
                                          shape: BoxShape.circle,
                                        )
                                      : null,
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${day.day}',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: isSelected
                                          ? Colors.white
                                          : colors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Container(
                                  width: 4,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: hasHistory
                                        ? colors.primary
                                        : Colors.transparent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: _canGoForward ? colors.textPrimary : colors.divider,
                    ),
                    onPressed: _canGoForward ? _nextWeek : null,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 44),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // ── Day detail ──────────────────────────────────────────────────────
        Expanded(
          child: (slots == null || slots.isEmpty)
              ? Center(
                  child: Text(
                    l.mealPlanHistoryNothingThisDay,
                    style:
                        TextStyle(color: colors.textSecondary, fontSize: 14),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: slots.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    indent: 16,
                    endIndent: 16,
                    color: colors.divider,
                  ),
                  itemBuilder: (context, index) => _HistoryTile(
                    slot: slots[index],
                    slotDate: _selectedDate,
                    recipeMap: widget.recipeMap,
                  ),
                ),
        ),
      ],
    );
  }
}

// ── Single history tile ───────────────────────────────────────────────────────

class _HistoryTile extends StatelessWidget {
  final MealSlot slot;
  final DateTime slotDate;
  final Map<String, Recipe> recipeMap;

  const _HistoryTile({
    required this.slot,
    required this.slotDate,
    required this.recipeMap,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);
    final recipe = recipeMap[slot.recipeId];

    final String title;
    final String? badge;
    final Color? badgeBg;
    final Color? badgeFg;
    final bool tappable;

    if (recipe == null) {
      title = slot.recipeTitle ?? '?';
      badge = l.mealPlanHistoryDeleted;
      badgeBg = colors.chipExcludedBackground;
      badgeFg = colors.error;
      tappable = false;
    } else {
      title = recipe.title;
      tappable = true;
      if (slot.recipeTitle != null && slot.recipeTitle != recipe.title) {
        badge = l.mealPlanHistoryRenamed;
        badgeBg = colors.textSecondary.withValues(alpha: 0.12);
        badgeFg = colors.textSecondary;
      } else if (recipe.updatedAt.isAfter(slotDate)) {
        badge = l.mealPlanHistoryUpdated;
        badgeBg = colors.successContainer;
        badgeFg = colors.success;
      } else {
        badge = null;
        badgeBg = null;
        badgeFg = null;
      }
    }

    final imagePath = recipe?.imagePath;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(children: [
        // Thumbnail
        if (imagePath != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.button),
            child: Image.file(
              File(imagePath),
              width: 48,
              height: 48,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const SizedBox(width: 48, height: 48),
            ),
          ),
          const SizedBox(width: 12),
        ] else ...[
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(AppRadius.button),
            ),
            child: Icon(Icons.restaurant_outlined, size: 22, color: colors.primary.withValues(alpha: 0.4)),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 14,
              color: recipe == null ? colors.textSecondary : colors.textPrimary,
            ),
          ),
        ),
        if (badge != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(AppRadius.strip),
            ),
            child: Text(
              badge,
              style: TextStyle(fontSize: 10, color: badgeFg),
            ),
          ),
        ],
        if (tappable)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Icon(Icons.chevron_right, size: 18, color: colors.divider),
          ),
      ]),
    );

    if (!tappable) return content;
    return InkWell(
      onTap: () => context.push('/recipes/${recipe!.id}'),
      child: content,
    );
  }
}
