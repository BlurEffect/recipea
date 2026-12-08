import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../data/seed_data.dart';
import '../../l10n/app_localizations.dart';
import '../../models/meal_plan.dart';
import '../../models/recipe.dart';
import '../../providers/category_providers.dart';
import '../../providers/custom_tag_providers.dart';
import '../../providers/meal_plan_providers.dart';
import '../../providers/recipe_providers.dart';
import '../../repositories/category_repository.dart';
import '../../repositories/custom_tag_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../widgets/app_bottom_nav_bar.dart';
import '../../widgets/empty_state.dart';

class MealPlanScreen extends ConsumerWidget {
  const MealPlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final plan = ref.watch(mealPlanProvider);
    final allRecipes = ref.watch(recipeListProvider);
    final locale = Localizations.localeOf(context).languageCode;

    final today = DateTime.now();
    final days = List.generate(7, (i) {
      final d = today.add(Duration(days: i));
      return DateTime(d.year, d.month, d.day);
    });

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
              l.navMealPlan,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            Text(
              l.mealPlanSubtitle,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.normal,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.history_outlined),
            tooltip: AppLocalizations.of(context)!.mealPlanHistoryTooltip,
            onPressed: () => context.push('/meal-plan/history'),
          ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'seed_history') {
                _seedHistory(ref, allRecipes);
              } else if (value == 'clear_history') {
                ref.read(mealPlanProvider.notifier).clearHistory();
              } else if (value == 'reseed_tags') {
                await CategoryRepository().reseedDefaults(seedCategories);
                await CustomTagRepository().reseedDefaults(seedTags);
                ref.invalidate(categoryProvider);
                ref.invalidate(customTagsProvider);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Tags & categories reset to defaults')),
                  );
                }
              } else if (value == 'clear') {
                showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: Text(l.mealPlanClearTitle),
                    content: Text(l.mealPlanClearBody),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text(l.cancel),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text(
                          l.clear,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    ],
                  ),
                ).then((confirmed) {
                  if (confirmed == true) {
                    ref.read(mealPlanProvider.notifier).clear();
                  }
                });
              }
            },
            itemBuilder: (_) => [
              if (kDebugMode) ...[
                PopupMenuItem(
                  value: 'seed_history',
                  child: Row(children: [
                    Icon(Icons.science_outlined, size: 20, color: colors.textSecondary),
                    const SizedBox(width: 12),
                    const Text('Seed 2y history'),
                  ]),
                ),
                PopupMenuItem(
                  value: 'clear_history',
                  child: Row(children: [
                    Icon(Icons.history_toggle_off_outlined, size: 20, color: colors.textSecondary),
                    const SizedBox(width: 12),
                    const Text('Clear history'),
                  ]),
                ),
                PopupMenuItem(
                  value: 'reseed_tags',
                  child: Row(children: [
                    Icon(Icons.label_off_outlined, size: 20, color: colors.textSecondary),
                    const SizedBox(width: 12),
                    const Text('Reset tags & categories'),
                  ]),
                ),
              ],
              PopupMenuItem(
                value: 'clear',
                child: Row(
                  children: [
                    Icon(Icons.delete_sweep_outlined, size: 20, color: colors.error),
                    const SizedBox(width: 12),
                    Text(
                      l.mealPlanClearPlan,
                      style: TextStyle(color: colors.error),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: const AppBottomNavBar(currentIndex: 1),
      body: allRecipes.isEmpty
          ? EmptyState(
              icon: Icons.menu_book_outlined,
              message: l.mealPlanNoRecipes,
              subMessage: l.mealPlanNoRecipesSubtitle,
              action: TextButton(
                onPressed: () => context.go('/recipes'),
                child: Text(l.goToRecipes),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: days.length,
              itemBuilder: (context, index) {
                final day = days[index];
                final isToday = index == 0;
                final dayLabel = DateFormat.MMMEd(locale).format(day);
                final header = isToday ? l.mealPlanToday(dayLabel) : dayLabel;
                final slots = plan.getSlotsForDay(day);

                return Card(
                  margin: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Day header
                      Container(
                        decoration: isToday
                            ? BoxDecoration(
                                color: colors.primary
                                    .withValues(alpha: 0.06),
                                border: Border(
                                  left: BorderSide(
                                      color: colors.primary, width: 4),
                                ),
                              )
                            : null,
                        padding: EdgeInsets.fromLTRB(
                            isToday ? 12 : 16, 4, 8, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                header,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: isToday
                                      ? colors.primary
                                      : colors.textPrimary,
                                ),
                              ),
                            ),
                            Tooltip(
                              message: l.mealPlanIncludeInShopping,
                              child: Checkbox(
                                value: plan.isDayIncluded(day),
                                onChanged: (_) => ref
                                    .read(mealPlanProvider.notifier)
                                    .toggleDayExcluded(day),
                                activeColor: colors.primary,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                visualDensity: VisualDensity.compact,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Slot rows — skip null slots and deleted recipes
                      ...() {
                        final rows = <Widget>[];
                        for (var slotIndex = 0; slotIndex < slots.length; slotIndex++) {
                          final slot = slots[slotIndex];
                          if (slot == null) continue;
                          final recipe = allRecipes.cast<Recipe?>().firstWhere(
                                (r) => r?.id == slot.recipeId,
                                orElse: () => null,
                              );
                          if (recipe == null) continue;
                          rows.add(_SlotRow(
                            key: ValueKey('${day}_$slotIndex'),
                            recipe: recipe,
                            slotServings: slot.servings,
                            onEdit: () => _showSlotEditSheet(
                              context,
                              ref,
                              day,
                              slotIndex,
                              plan,
                              allRecipes,
                            ),
                            onRemove: () => _confirmRemoveSlot(
                              context,
                              ref,
                              day,
                              slotIndex,
                            ),
                            onNavigate: () =>
                                context.push('/recipes/${recipe.id}'),
                          ));
                        }
                        if (rows.isNotEmpty) rows.insert(0, const Divider(height: 1));
                        return rows;
                      }(),
                      // Add slot button
                      const Divider(height: 1),
                      InkWell(
                        onTap: () => _addMeal(context, ref, day, allRecipes),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 10),
                          child: Row(
                            children: [
                              Icon(
                                Icons.add,
                                size: 16,
                                color: colors.primary.withValues(alpha: 0.8),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                l.mealPlanAddMeal,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: colors.primary.withValues(alpha: 0.8),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
      ),
    );
  }

  Future<void> _showSlotEditSheet(
    BuildContext context,
    WidgetRef ref,
    DateTime day,
    int slotIndex,
    MealPlan plan,
    List<Recipe> allRecipes,
  ) {
    final slot = plan.getSlotsForDay(day)[slotIndex];
    if (slot == null) return Future.value();
    final recipe = allRecipes.cast<Recipe?>().firstWhere(
      (r) => r?.id == slot.recipeId,
      orElse: () => null,
    );
    if (recipe == null) return Future.value();

    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      builder: (_) => _SlotEditSheet(
        currentRecipe: recipe,
        slotServings: slot.servings,
        allRecipes: allRecipes,
        onServingsChanged: (servings) => ref
            .read(mealPlanProvider.notifier)
            .setSlotServings(day, slotIndex, servings),
        onPickRecipe: (newRecipe) {
          ref.read(mealPlanProvider.notifier).setSlotRecipe(
            day, slotIndex, newRecipe.id, recipeTitle: newRecipe.title,
          );
          ref.read(mealPlanProvider.notifier).setSlotServings(day, slotIndex, null);
        },
      ),
    );
  }

  Future<void> _confirmRemoveSlot(
    BuildContext context,
    WidgetRef ref,
    DateTime day,
    int slotIndex,
  ) async {
    final l = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.mealPlanRemoveSlotTitle),
        content: Text(l.mealPlanRemoveSlotBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              l.mealPlanRemoveMeal,
              style: TextStyle(color: AppColors.of(context).error),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      ref.read(mealPlanProvider.notifier).removeSlot(day, slotIndex);
    }
  }

  Future<void> _addMeal(
    BuildContext context,
    WidgetRef ref,
    DateTime day,
    List<Recipe> allRecipes,
  ) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      builder: (_) => _RecipePickerSheet(
        currentRecipeId: null,
        allRecipes: allRecipes,
        onPick: (recipe, servingsOverride) {
          ref.read(mealPlanProvider.notifier).addRecipeToDay(
            day, recipe.id,
            recipeTitle: recipe.title,
            servings: servingsOverride,
          );
        },
      ),
    );
  }

  void _seedHistory(WidgetRef ref, List<Recipe> allRecipes) {
    if (allRecipes.isEmpty) return;
    final rng = Random();
    final today = DateTime.now();
    final todayMidnight = DateTime(today.year, today.month, today.day);
    final slots = <String, List<MealSlot?>>{};
    for (int i = 1; i <= 730; i++) {
      final day = todayMidnight.subtract(Duration(days: i));
      final count = rng.nextInt(4); // 0–3 meals per day
      if (count == 0) continue;
      final key = '${day.year}-'
          '${day.month.toString().padLeft(2, '0')}-'
          '${day.day.toString().padLeft(2, '0')}';
      slots[key] = List.generate(count, (_) {
        final recipe = allRecipes[rng.nextInt(allRecipes.length)];
        return MealSlot(recipeId: recipe.id, recipeTitle: recipe.title);
      });
    }
    ref.read(mealPlanProvider.notifier).seedDebugHistory(slots);
  }
}

class _SlotRow extends StatelessWidget {
  final Recipe recipe;
  final int? slotServings;
  final VoidCallback onEdit;
  final VoidCallback onRemove;
  final VoidCallback onNavigate;

  const _SlotRow({
    super.key,
    required this.recipe,
    required this.slotServings,
    required this.onEdit,
    required this.onRemove,
    required this.onNavigate,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);
    final hasImage = recipe.imagePath != null;
    final effectiveServings = slotServings ?? recipe.servings;

    return InkWell(
      onTap: onNavigate,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, hasImage ? 8 : 10, 8, hasImage ? 8 : 10),
        child: Row(
          children: [
            if (hasImage) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.componentChip),
                child: Image.file(
                  File(recipe.imagePath!),
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      const SizedBox(width: 40, height: 40),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    recipe.title,
                    style: TextStyle(fontSize: 14, color: colors.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    l.detailServings(effectiveServings),
                    style: TextStyle(fontSize: 12, color: colors.textSecondary),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 16),
              color: colors.textSecondary,
              onPressed: onEdit,
              tooltip: l.mealPlanChangeRecipe,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            ),
            IconButton(
              icon: const Icon(Icons.close, size: 16),
              color: colors.error,
              onPressed: onRemove,
              tooltip: l.mealPlanRemoveMeal,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecipePickerSheet extends StatefulWidget {
  final String? currentRecipeId;
  final List<Recipe> allRecipes;
  final void Function(Recipe recipe, int? servingsOverride) onPick;

  const _RecipePickerSheet({
    required this.currentRecipeId,
    required this.allRecipes,
    required this.onPick,
  });

  @override
  State<_RecipePickerSheet> createState() => _RecipePickerSheetState();
}

class _RecipePickerSheetState extends State<_RecipePickerSheet> {
  final _searchController = TextEditingController();
  final _servingsController = TextEditingController();
  String _query = '';
  Recipe? _selectedRecipe;
  int _servings = 1;

  @override
  void dispose() {
    _searchController.dispose();
    _servingsController.dispose();
    super.dispose();
  }

  void _selectRecipe(Recipe recipe) {
    setState(() {
      _selectedRecipe = recipe;
      _servings = recipe.servings;
      _servingsController.text = '${recipe.servings}';
    });
  }

  void _setServings(int v) {
    if (v < 1 || v > 99) return;
    setState(() {
      _servings = v;
      _servingsController.text = '$v';
    });
  }

  void _confirm(BuildContext context) {
    final recipe = _selectedRecipe!;
    final override = _servings == recipe.servings ? null : _servings;
    widget.onPick(recipe, override);
    Navigator.pop(context);
  }

  Widget _dragHandle(AppColors colors) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Container(
          width: 40,
          height: 4,
          decoration: BoxDecoration(
            color: colors.divider,
            borderRadius: BorderRadius.circular(AppRadius.dot),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);

    return DraggableScrollableSheet(
      initialChildSize: _selectedRecipe != null ? 0.5 : 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: _selectedRecipe != null
              ? _buildConfirm(context, colors, l)
              : _buildBrowse(context, colors, l, scrollController),
        );
      },
    );
  }

  // ── Confirm step ─────────────────────────────────────────────────────────────

  Widget _buildConfirm(BuildContext context, AppColors colors, AppLocalizations l) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _dragHandle(colors),
        // Recipe title
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _selectedRecipe!.title,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: colors.textPrimary,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        // Servings row
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(
            children: [
              Text(
                l.editServingsLabel,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline),
                iconSize: 24,
                color: _servings > 1 ? colors.primary : colors.divider,
                onPressed: _servings > 1 ? () => _setServings(_servings - 1) : null,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              ),
              SizedBox(
                width: 52,
                child: TextField(
                  controller: _servingsController,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 4),
                    border: InputBorder.none,
                  ),
                  onChanged: (v) {
                    final n = int.tryParse(v.trim());
                    if (n != null && n >= 1 && n <= 99) {
                      setState(() => _servings = n);
                    }
                  },
                ),
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline),
                iconSize: 24,
                color: _servings < 99 ? colors.primary : colors.divider,
                onPressed: _servings < 99 ? () => _setServings(_servings + 1) : null,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              ),
            ],
          ),
        ),
        const Spacer(),
        const Divider(height: 1),
        // Action buttons
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
          child: Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => _selectedRecipe = null),
                  child: Text(l.mealPlanChangeRecipe),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _confirm(context),
                  child: Text(l.mealPlanAddMeal),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Browse step ───────────────────────────────────────────────────────────────

  Widget _buildBrowse(BuildContext context, AppColors colors, AppLocalizations l,
      ScrollController scrollController) {
    final filtered = widget.allRecipes
        .where((r) =>
            _query.isEmpty ||
            r.title.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return Column(
      children: [
        _dragHandle(colors),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              l.mealPlanChooseRecipe,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: colors.textPrimary,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          child: TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: l.mealPlanSearchRecipes,
              prefixIcon: const Icon(Icons.search, size: 20),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    l.mealPlanNoResults,
                    style: TextStyle(color: colors.textSecondary),
                  ),
                )
              : ListView.builder(
                  controller: scrollController,
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final recipe = filtered[index];
                    final isCurrent = recipe.id == widget.currentRecipeId;
                    return ListTile(
                      title: Text(
                        recipe.title,
                        style: TextStyle(
                          fontSize: 15,
                          color: isCurrent ? colors.primary : colors.textPrimary,
                          fontWeight: isCurrent ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                      trailing: isCurrent
                          ? Icon(Icons.check, color: colors.primary)
                          : null,
                      onTap: () => _selectRecipe(recipe),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _SlotEditSheet extends StatefulWidget {
  final Recipe currentRecipe;
  final int? slotServings;
  final List<Recipe> allRecipes;
  final ValueChanged<int?> onServingsChanged;
  final ValueChanged<Recipe> onPickRecipe;

  const _SlotEditSheet({
    required this.currentRecipe,
    required this.slotServings,
    required this.allRecipes,
    required this.onServingsChanged,
    required this.onPickRecipe,
  });

  @override
  State<_SlotEditSheet> createState() => _SlotEditSheetState();
}

class _SlotEditSheetState extends State<_SlotEditSheet> {
  late int _servings;
  late TextEditingController _servingsController;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _servings = widget.slotServings ?? widget.currentRecipe.servings;
    _servingsController = TextEditingController(text: '$_servings');
  }

  @override
  void dispose() {
    _servingsController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _setServings(int v) {
    if (v < 1 || v > 99) return;
    setState(() {
      _servings = v;
      _servingsController.text = '$v';
    });
    widget.onServingsChanged(v == widget.currentRecipe.servings ? null : v);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);
    final filtered = widget.allRecipes
        .where((r) =>
            _query.isEmpty ||
            r.title.toLowerCase().contains(_query.toLowerCase()))
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: Column(
            children: [
              // Drag handle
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
              // Title + current recipe subtitle
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.mealPlanChangeRecipe,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.currentRecipe.title,
                      style: TextStyle(fontSize: 13, color: colors.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // Servings row
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                child: Row(
                  children: [
                    Text(
                      l.editServingsLabel,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      iconSize: 24,
                      color: _servings > 1 ? colors.primary : colors.divider,
                      onPressed:
                          _servings > 1 ? () => _setServings(_servings - 1) : null,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 40, minHeight: 40),
                    ),
                    SizedBox(
                      width: 52,
                      child: TextField(
                        controller: _servingsController,
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                        decoration: const InputDecoration(
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 4),
                          border: InputBorder.none,
                        ),
                        onChanged: (v) {
                          final n = int.tryParse(v.trim());
                          if (n != null && n >= 1 && n <= 99) {
                            setState(() => _servings = n);
                            widget.onServingsChanged(
                                n == widget.currentRecipe.servings ? null : n);
                          }
                        },
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      iconSize: 24,
                      color: _servings < 99 ? colors.primary : colors.divider,
                      onPressed: _servings < 99
                          ? () => _setServings(_servings + 1)
                          : null,
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 40, minHeight: 40),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Search — directly above the list
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: l.mealPlanSearchRecipes,
                    prefixIcon: const Icon(Icons.search, size: 20),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              // Recipe list
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          l.mealPlanNoResults,
                          style: TextStyle(color: colors.textSecondary),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollController,
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final recipe = filtered[index];
                          final isCurrent =
                              recipe.id == widget.currentRecipe.id;
                          return ListTile(
                            title: Text(
                              recipe.title,
                              style: TextStyle(
                                fontSize: 15,
                                color: isCurrent
                                    ? colors.primary
                                    : colors.textPrimary,
                                fontWeight: isCurrent
                                    ? FontWeight.w600
                                    : FontWeight.normal,
                              ),
                            ),
                            trailing: isCurrent
                                ? Icon(Icons.check, color: colors.primary)
                                : null,
                            onTap: () {
                              widget.onPickRecipe(recipe);
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
