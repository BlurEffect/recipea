import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_radius.dart';
import '../providers/meal_plan_providers.dart';
import '../theme/app_colors.dart';

class AddToMealPlanSheet extends ConsumerWidget {
  final String recipeId;
  final String recipeTitle;
  final int? servings;

  const AddToMealPlanSheet({
    super.key,
    required this.recipeId,
    required this.recipeTitle,
    this.servings,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);
    final locale = Localizations.localeOf(context).languageCode;
    final plan = ref.watch(mealPlanProvider);

    final today = DateTime.now();
    final days = List.generate(7, (i) {
      final d = today.add(Duration(days: i));
      return DateTime(d.year, d.month, d.day);
    });

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.divider,
                  borderRadius: BorderRadius.circular(AppRadius.dot),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  l.addToMealPlanTitle,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  l.addToMealPlanChooseDay(recipeTitle),
                  style: TextStyle(
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.separated(
                controller: scrollController,
                itemCount: days.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final day = days[i];
                  final isToday = i == 0;
                  final dayLabel = DateFormat.MMMEd(locale).format(day);
                  final header = isToday ? l.addToMealPlanToday(dayLabel) : dayLabel;
                  final existingCount =
                      plan.getSlotsForDay(day).whereType<String>().length;

                  return ListTile(
                    title: Text(
                      header,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: isToday ? colors.primary : colors.textPrimary,
                      ),
                    ),
                    subtitle: existingCount > 0
                        ? Text(
                            l.addToMealPlanPlanned(existingCount),
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          )
                        : null,
                    trailing: Icon(
                      Icons.add_circle_outline,
                      color: colors.primary,
                    ),
                    onTap: () {
                      ref
                          .read(mealPlanProvider.notifier)
                          .addRecipeToDay(day, recipeId,
                              recipeTitle: recipeTitle, servings: servings);
                      final router = GoRouter.of(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(l.addToMealPlanAdded(recipeTitle, dayLabel)),
                          duration: const Duration(seconds: 2),
                          action: SnackBarAction(
                            label: l.addToMealPlanView,
                            onPressed: () => router.push('/meal-plan'),
                          ),
                        ),
                      );
                      Navigator.pop(context);
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
