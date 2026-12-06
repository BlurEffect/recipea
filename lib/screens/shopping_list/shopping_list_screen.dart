import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/seed_data.dart';
import '../../theme/app_radius.dart';
import '../../utils/quantity_format.dart';
import '../../l10n/app_localizations.dart';
import '../../models/shopping_item.dart';
import '../../providers/meal_plan_providers.dart';
import '../../providers/recipe_providers.dart';
import '../../theme/app_colors.dart';
import '../../widgets/app_bottom_nav_bar.dart';
import '../../widgets/empty_state.dart';

class ShoppingListScreen extends ConsumerWidget {
  const ShoppingListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final locale = Localizations.localeOf(context).languageCode;
    final shoppingList = ref.watch(shoppingListProvider);
    final items = shoppingList.items;

    String? generatedLabel;
    if (shoppingList.generatedAt != null) {
      final dateStr = DateFormat.yMMMd(locale).format(shoppingList.generatedAt!);
      generatedLabel = l.shoppingGeneratedOn(dateStr);
    }

    final colors = AppColors.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (_, _) => context.go('/recipes'),
      child: Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l.shoppingListTitle,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (generatedLabel != null)
              Text(
                generatedLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  color: colors.textSecondary,
                ),
              ),
          ],
        ),
        actions: [
          if (items.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.share_outlined),
              tooltip: l.shoppingShareTooltip,
              onPressed: () => _shareList(context, shoppingList),
            ),
          if (items.any((i) => i.checked))
            IconButton(
              icon: const Icon(Icons.remove_done_outlined),
              tooltip: l.shoppingClearCheckedTooltip,
              onPressed: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: Text(l.shoppingClearCheckedTitle),
                    content: Text(l.shoppingClearCheckedBody),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(l.cancel),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(l.clear),
                      ),
                    ],
                  ),
                );
                if (confirmed == true) {
                  ref.read(shoppingListProvider.notifier).removeChecked();
                }
              },
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: l.shoppingGenerateTooltip,
            onPressed: () async {
              if (items.isNotEmpty) {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: Text(l.shoppingRegenerateTitle),
                    content: Text(l.shoppingRegenerateBody),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(l.cancel),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(l.shoppingRegenerateAction),
                      ),
                    ],
                  ),
                );
                if (confirmed != true || !context.mounted) return;
              }
              ref.read(shoppingListProvider.notifier).generate(
                  ref.read(mealPlanSlotEntriesProvider),
                  ref.read(recipeListProvider),
                  AppLocalizations.of(context)!);
            },
          ),
        ],
      ),
      bottomNavigationBar: const AppBottomNavBar(currentIndex: 2),
      body: items.isEmpty
          ? EmptyState(
              icon: Icons.shopping_cart_outlined,
              message: shoppingList.generatedAt == null
                  ? l.shoppingEmptyTitle
                  : l.shoppingEmptyGeneratedTitle,
              subMessage: shoppingList.generatedAt == null
                  ? l.shoppingEmptySubtitle
                  : l.shoppingEmptyGeneratedSubtitle,
              action: TextButton(
                onPressed: () => context.go('/meal-plan'),
                child: Text(l.shoppingGoToMealPlan),
              ),
            )
          : ReorderableListView.builder(
              key: ValueKey(shoppingList.generatedAt?.millisecondsSinceEpoch ?? 0),
              padding: const EdgeInsets.symmetric(vertical: 8),
              proxyDecorator: (child, _, animation) => Material(
                elevation: 4,
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.card),
                shadowColor: Colors.black26,
                child: child,
              ),
              itemCount: items.length,
              onReorder: (oldIndex, newIndex) => ref
                  .read(shoppingListProvider.notifier)
                  .reorder(oldIndex, newIndex),
              itemBuilder: (context, index) {
                final item = items[index];
                final sep = decimalSepForLocale(locale);
                final displayAmount = item.localizedAmount(
                    (key) => localizeUnit(key, l),
                    decimalSep: sep);
                return Row(
                  key: ValueKey('${item.name}_${item.unitKey ?? item.amount}_$index'),
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        value: item.checked,
                        onChanged: (_) =>
                            ref.read(shoppingListProvider.notifier).toggle(index),
                        activeColor: colors.primary,
                        dense: true,
                        visualDensity: const VisualDensity(vertical: -2),
                        title: Text(
                          item.name,
                          style: TextStyle(
                            fontSize: 15,
                            color: item.checked
                                ? colors.textSecondary
                                : colors.textPrimary,
                            decoration:
                                item.checked ? TextDecoration.lineThrough : null,
                          ),
                        ),
                        subtitle: displayAmount.isNotEmpty
                            ? Text(
                                displayAmount,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: item.checked
                                      ? colors.textSecondary
                                          .withValues(alpha: 0.6)
                                      : colors.primary,
                                  fontWeight: FontWeight.w500,
                                  decoration: item.checked
                                      ? TextDecoration.lineThrough
                                      : null,
                                ),
                              )
                            : null,
                      ),
                    ),
                    ReorderableDragStartListener(
                      index: index,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Icon(Icons.drag_handle, color: colors.divider),
                      ),
                    ),
                  ],
                );
              },
            ),
      ),
    );
  }
}
void _shareList(BuildContext context, ShoppingList list) {
  final l = AppLocalizations.of(context)!;
  final locale = Localizations.localeOf(context).languageCode;
  final sep = decimalSepForLocale(locale);
  final pending = list.items.where((i) => !i.checked).toList();
  final String body;
  if (pending.isEmpty) {
    body = l.shoppingShareCheckedOff;
  } else {
    body = pending.map((i) {
      final amount = i.localizedAmount(
          (key) => localizeUnit(key, l), decimalSep: sep);
      return '• ${amount.isNotEmpty ? '$amount  ' : ''}${i.name}';
    }).join('\n');
  }
  Share.share('${l.shoppingShareHeader}\n${'─' * 20}\n$body');
}
