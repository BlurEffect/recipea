import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/seed_data.dart';
import '../../data/tag_definitions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/ingredient.dart';
import '../../models/recipe.dart';
import '../../models/recipe_step.dart';
import '../../providers/category_providers.dart';
import '../../providers/custom_tag_providers.dart';
import '../../providers/meal_plan_providers.dart';
import '../../providers/recipe_providers.dart';
import 'package:pdf/pdf.dart';

import '../../services/pdf_export_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../utils/quantity_format.dart';
import '../../utils/recipe_graph.dart';
import '../../widgets/add_to_meal_plan_sheet.dart';
import '../../widgets/tag_chip.dart';

class DetailScreen extends ConsumerStatefulWidget {
  final String recipeId;

  const DetailScreen({super.key, required this.recipeId});

  @override
  ConsumerState<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends ConsumerState<DetailScreen> {
  bool _showCombinedIngredients = false;
  int _targetServings = 1;
  int? _lastRecipeServings;
  bool _stepImagesVisible = true;

  @override
  Widget build(BuildContext context) {
    final recipe = ref.watch(recipeByIdProvider(widget.recipeId));

    final allTags = ref.watch(allTagsProvider);
    final recipeMap = ref.watch(recipeMapProvider);
    final allRecipes = recipeMap.values.toList();

    if (recipe == null) {
      final l = AppLocalizations.of(context)!;
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l.detailRecipeNotFound)),
      );
    }

    // Sync serving counter when recipe's base servings changes (e.g. after edit).
    if (recipe.servings != _lastRecipeServings) {
      _targetServings = recipe.servings;
      _lastRecipeServings = recipe.servings;
    }
    final scaleFactor = _targetServings / recipe.servings;

    // Always use allTagIds — for standalone it returns recipe.tagIds unchanged;
    // for composite it adds linked component tags (deduped, own tags first).
    final tagIds = allTagIds(recipe, allRecipes);

    final usedIn = allRecipes
        .where((r) => r.isComposite && r.componentOrder.contains(recipe.id))
        .toList();

    return Scaffold(
      backgroundColor: AppColors.of(context).background,
      body: CustomScrollView(
        slivers: [
          _RecipeAppBar(recipe: recipe, scaleFactor: scaleFactor, targetServings: _targetServings),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Title
                  Text(
                    recipe.title,
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                      color: AppColors.of(context).textPrimary,
                    ),
                  ),
                  // Last cooked date — directly below title
                  ...() {
                    final lastCookedMap = ref.watch(lastCookedMapProvider);
                    final date = lastCookedMap[recipe.id];
                    if (date == null) return <Widget>[];
                    final locale = Localizations.localeOf(context).languageCode;
                    final l2 = AppLocalizations.of(context)!;
                    return [
                      const SizedBox(height: 4),
                      Text(
                        l2.detailLastCooked(DateFormat.yMMMd(locale).format(date)),
                        style: TextStyle(fontSize: 12, color: AppColors.of(context).textSecondary),
                      ),
                    ];
                  }(),
                  // Recipe image
                  if (recipe.imagePath != null) ...[
                    const SizedBox(height: 16),
                    _buildRecipeImage(recipe.imagePath!),
                  ],
                  // Tags
                  if (tagIds.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: tagIds
                          .map((id) => tagByIdAll(id, allTags))
                          .whereType<TagDefinition>()
                          .map((t) => TagChip(tag: t, isSelected: true))
                          .toList(),
                    ),
                  ],
                  // Cook's notes
                  if (recipe.description != null &&
                      recipe.description!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _DescriptionCard(text: recipe.description!),
                  ],
                  // Component chips (composite only)
                  if (recipe.isComposite) ...[
                    const SizedBox(height: 16),
                    _buildComponentChips(recipe, recipeMap),
                  ],
                  // "Part of" back-links
                  if (usedIn.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _UsedInSection(recipes: usedIn),
                  ],
                  const SizedBox(height: 20),
                  // Serving scaler — immediately above ingredients
                  _ServingScaler(
                    target: _targetServings,
                    onDecrement: _targetServings > 1
                        ? () => setState(() => _targetServings--)
                        : null,
                    onIncrement: _targetServings < 99
                        ? () => setState(() => _targetServings++)
                        : null,
                  ),
                  const SizedBox(height: 12),
                  // Ingredients
                  if (recipe.isComposite)
                    _buildCompositeIngredients(recipe, allRecipes, recipeMap,
                        scaleFactor: scaleFactor)
                  else if (recipe.ingredients.isNotEmpty) ...[
                    _SectionHeader(title: AppLocalizations.of(context)!.detailIngredients),
                    const SizedBox(height: 12),
                    ..._ingredientRows(recipe.ingredients,
                        scaleFactor: scaleFactor),
                    const SizedBox(height: 24),
                  ],
                  // Steps
                  if (recipe.isComposite)
                    _buildCompositeSteps(recipe, allRecipes, recipeMap)
                  else if (recipe.steps.isNotEmpty) ...[
                    _buildStepsHeader(recipe.steps),
                    const SizedBox(height: 12),
                    ...recipe.steps.map(
                      (step) => _StandalonStepTile(
                        number: step.order + 1,
                        instruction: step.instruction,
                        imagePath: step.imagePath,
                        globalImagesVisible: _stepImagesVisible,
                      ),
                    ),
                  ],
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Recipe image ──────────────────────────────────────────────────────────

  Widget _buildRecipeImage(String imagePath) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = (constraints.maxWidth * 0.5).clamp(120.0, 280.0);
        return Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: SizedBox(
              width: size,
              height: size,
              child: Image.file(
                File(imagePath),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) =>
                    Container(color: AppColors.of(context).divider),
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Steps header with optional image toggle ───────────────────────────────

  Widget _buildStepsHeader(List<RecipeStep> steps) {
    final l = AppLocalizations.of(context)!;
    final hasImages = steps.any((s) => s.imagePath != null);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(child: _SectionHeader(title: l.detailSteps)),
        if (hasImages)
          TextButton(
            onPressed: () => setState(() => _stepImagesVisible = !_stepImagesVisible),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.only(left: 8),
              minimumSize: const Size(0, 32),
            ),
            child: Text(
              _stepImagesVisible ? l.editHideImages : l.editShowImages,
              style: const TextStyle(fontSize: 12),
            ),
          ),
      ],
    );
  }

  // ── Component chips header ─────────────────────────────────────────────────

  Widget _buildComponentChips(Recipe recipe, Map<String, Recipe> recipeMap) {
    final linkedIds = recipe.linkedRecipeIds;
    final chips = <Widget>[];
    for (int i = 0; i < linkedIds.length; i++) {
      final id = linkedIds[i];
      final linked = recipeMap[id];
      if (linked == null) {
        chips.add(Chip(
          avatar: const Icon(Icons.warning_amber_rounded,
              size: 16, color: Colors.orange),
          label: Text(
            AppLocalizations.of(context)!.detailDeletedComponent,
            style: const TextStyle(fontSize: 12, color: Colors.orange),
          ),
          backgroundColor: Colors.orange.shade50,
          side: BorderSide(color: Colors.orange.shade200),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.componentChip)),
          padding: EdgeInsets.zero,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ));
      } else {
        final color = componentColor(id);
        chips.add(ActionChip(
          avatar: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          label: Text(linked.title, style: const TextStyle(fontSize: 12)),
          backgroundColor: color.withValues(alpha: 0.12),
          side: BorderSide(color: color.withValues(alpha: 0.6)),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.componentChip)),
          padding: EdgeInsets.zero,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          onPressed: () => context.push('/recipes/${linked.id}'),
        ));
      }
    }
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.detailContains.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: chips),
      ],
    );
  }

  // ── Composite ingredients ──────────────────────────────────────────────────

  Widget _buildCompositeIngredients(
      Recipe recipe, List<Recipe> allRecipes, Map<String, Recipe> recipeMap,
      {double scaleFactor = 1.0}) {
    final hasIngredients = allIngredients(recipe, allRecipes).isNotEmpty;
    if (!hasIngredients) return const SizedBox.shrink();

    final l = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _SectionHeader(title: l.detailIngredients)),
            SegmentedButton<bool>(
              style: SegmentedButton.styleFrom(
                textStyle: const TextStyle(fontSize: 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                minimumSize: const Size(0, 32),
              ),
              segments: [
                ButtonSegment(value: false, label: Text(l.detailSeparate)),
                ButtonSegment(value: true, label: Text(l.detailCombined)),
              ],
              selected: {_showCombinedIngredients},
              onSelectionChanged: (v) =>
                  setState(() => _showCombinedIngredients = v.first),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_showCombinedIngredients)
          ..._ingredientRows(
              _scaledAllIngredients(recipe, allRecipes, recipeMap, scaleFactor))
        else
          _buildSeparateIngredients(recipe, allRecipes, recipeMap,
              scaleFactor: scaleFactor),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _buildSeparateIngredients(
      Recipe recipe, List<Recipe> allRecipes, Map<String, Recipe> recipeMap,
      {double scaleFactor = 1.0}) {
    final blocks = <Widget>[];

    final l = AppLocalizations.of(context)!;
    for (final entry in recipe.componentOrder) {
      if (entry == 'self') {
        if (recipe.ingredients.isEmpty) continue;
        blocks.add(_IngredientBlock(
          title: l.detailThisRecipe,
          ingredients: recipe.ingredients,
          color: AppColors.of(context).primary,
          scaleFactor: scaleFactor,
        ));
      } else {
        final linked = recipeMap[entry];
        if (linked == null) continue;
        if (linked.ingredients.isEmpty) continue;
        final componentScale = _componentScaleFactor(recipe, linked, scaleFactor);
        blocks.add(_IngredientBlock(
          title: linked.title,
          ingredients: linked.ingredients,
          color: componentColor(entry),
          scaleFactor: componentScale,
        ));
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks,
    );
  }

  /// Scale factor for a component's ingredients relative to the composite's
  /// current target servings. If both recipes declare servings, we scale the
  /// component by targetServings/component.servings; otherwise fall back to
  /// the composite's scaleFactor.
  double _componentScaleFactor(
      Recipe composite, Recipe component, double compositeScaleFactor) {
    if (component.servings > 0) {
      // compositeScaleFactor = targetServings / composite.servings
      // component target     = targetServings / component.servings
      //                      = compositeScaleFactor * (composite.servings / component.servings)
      return compositeScaleFactor * (composite.servings / component.servings);
    }
    return compositeScaleFactor;
  }

  /// Collects all ingredients for the combined view with per-component scaling
  /// applied, then aggregates same-name/unit/note ingredients by summing quantities.
  List<Ingredient> _scaledAllIngredients(Recipe recipe,
      List<Recipe> allRecipes, Map<String, Recipe> recipeMap, double scaleFactor) {
    // 1. Collect all scaled ingredients in component order.
    final raw = <Ingredient>[];
    for (final entry in recipe.componentOrder) {
      if (entry == 'self') {
        raw.addAll(_applyScale(recipe.ingredients, scaleFactor));
      } else {
        final linked = recipeMap[entry];
        if (linked == null) continue;
        final componentScale = _componentScaleFactor(recipe, linked, scaleFactor);
        raw.addAll(_applyScale(linked.ingredients, componentScale));
      }
    }
    if (raw.isEmpty) raw.addAll(_applyScale(recipe.ingredients, scaleFactor));

    // 2. Accumulate numeric quantities by (name, unit, note).
    final Map<(String, String, String), double> sums = {};
    final Map<(String, String, String), Ingredient> templates = {};
    for (final ing in raw) {
      if (ing.quantity == null) continue;
      final key = (
        ing.name.trim().toLowerCase(),
        (ing.unit ?? '').trim().toLowerCase(),
        (ing.note ?? '').trim().toLowerCase(),
      );
      templates.putIfAbsent(key, () => ing);
      sums[key] = (sums[key] ?? 0) + ing.quantity!;
    }

    // 3. Build result: aggregated numeric ingredients in first-occurrence order.
    final result = <Ingredient>[];
    final seen = <(String, String, String)>{};
    for (final ing in raw) {
      if (ing.quantity == null) continue;
      final key = (
        ing.name.trim().toLowerCase(),
        (ing.unit ?? '').trim().toLowerCase(),
        (ing.note ?? '').trim().toLowerCase(),
      );
      if (seen.add(key)) {
        final t = templates[key]!;
        result.add(Ingredient(
            name: t.name, quantity: sums[key], unit: t.unit, note: t.note));
      }
    }

    // 4. Append no-quantity ingredients, deduplicated by (name, note).
    final noQtySeen = <(String, String)>{};
    for (final ing in raw) {
      if (ing.quantity != null) continue;
      final key = (
        ing.name.trim().toLowerCase(),
        (ing.note ?? '').trim().toLowerCase(),
      );
      if (noQtySeen.add(key)) result.add(ing);
    }

    return result;
  }

  List<Ingredient> _applyScale(List<Ingredient> ingredients, double factor) {
    if (factor == 1.0) return ingredients;
    return ingredients
        .map((ing) => ing.quantity != null
            ? Ingredient(
                name: ing.name,
                quantity: ing.quantity! * factor,
                unit: ing.unit,
                note: ing.note,
              )
            : ing)
        .toList();
  }

  // ── Composite steps ───────────────────────────────────────────────────────

  Widget _buildCompositeSteps(
      Recipe recipe, List<Recipe> allRecipes, Map<String, Recipe> recipeMap) {
    final ordered = resolveStepOrder(recipe, allRecipes);
    if (ordered.isEmpty) return const SizedBox.shrink();

    final tiles = <Widget>[];
    for (int i = 0; i < ordered.length; i++) {
      final entry = ordered[i];
      final isOwn = entry.sourceRecipeId == 'self';
      final color = isOwn ? AppColors.of(context).primary : componentColor(entry.sourceRecipeId);
      final l = AppLocalizations.of(context)!;
      final sourceTitle = isOwn
          ? null
          : (recipeMap[entry.sourceRecipeId]?.title ?? l.detailDeletedComponent);
      tiles.add(_CompositeStepTile(
        number: i + 1,
        instruction: entry.step.instruction,
        imagePath: entry.step.imagePath,
        color: color,
        sourceTitle: sourceTitle,
        globalImagesVisible: _stepImagesVisible,
      ));
    }

    final allSteps = ordered.map((e) => e.step).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildStepsHeader(allSteps),
        const SizedBox(height: 12),
        ...tiles,
      ],
    );
  }

  // ── Shared helper ─────────────────────────────────────────────────────────

  List<Widget> _ingredientRows(List<Ingredient> ingredients,
      {double scaleFactor = 1.0}) {
    final l = AppLocalizations.of(context)!;
    final sep = decimalSepForLocale(
        Localizations.localeOf(context).languageCode);
    return ingredients
        .map((ing) {
          final amountStr = _buildAmountStr(ing, scaleFactor, l, sep);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 7),
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: AppColors.of(context).primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(
                        fontSize: 15,
                        color: AppColors.of(context).textPrimary,
                      ),
                      children: [
                        if (amountStr.isNotEmpty)
                          TextSpan(
                            text: '$amountStr  ',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.of(context).primary,
                            ),
                          ),
                        TextSpan(text: ing.name),
                        if (ing.note != null && ing.note!.isNotEmpty)
                          TextSpan(
                            text: '  (${ing.note})',
                            style: TextStyle(
                              fontSize: 13,
                              color: AppColors.of(context).textSecondary,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        })
        .toList();
  }
}

// ── Sub-widgets ───────────────────────────────────────────────────────────────

class _RecipeAppBar extends ConsumerWidget {
  final Recipe recipe;
  final double scaleFactor;
  final int targetServings;

  const _RecipeAppBar({required this.recipe, this.scaleFactor = 1.0, required this.targetServings});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    return SliverAppBar(
      pinned: true,
      backgroundColor: colors.background,
      foregroundColor: colors.textPrimary,
      leadingWidth: 96,
      leading: Row(
        children: [
          const BackButton(),
          IconButton(
            icon: const Icon(Icons.format_list_bulleted),
            onPressed: () => context.go('/recipes'),
            tooltip: AppLocalizations.of(context)!.detailHomeTooltip,
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.edit_outlined),
          onPressed: () => context.push('/recipes/${recipe.id}/edit'),
          tooltip: AppLocalizations.of(context)!.detailEditTooltip,
        ),
        PopupMenuButton<String>(
          onSelected: (value) async {
            if (value == 'add_to_plan') {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                backgroundColor: colors.surface,
                shape: const RoundedRectangleBorder(
                  borderRadius:
                      BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
                ),
                builder: (_) => AddToMealPlanSheet(
                  recipeId: recipe.id,
                  recipeTitle: recipe.title,
                  servings: targetServings,
                ),
              );
            } else if (value == 'export') {
              final dismiss = _showExportLoading(context);
              try {
                final repo = ref.read(recipeRepositoryProvider);
                final allTags = ref.read(allTagsProvider);
                final allCategories = ref.read(categoryProvider);
                final json =
                    await repo.exportToJson([recipe.id], allTags, allCategories);
                final dir = await getTemporaryDirectory();
                final slug = recipe.title
                    .toLowerCase()
                    .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
                    .replaceAll(RegExp(r'^_|_$'), '');
                final file = File('${dir.path}/$slug.recipea');
                await file.writeAsString(json);
                dismiss();
                if (context.mounted) {
                  await Share.shareXFiles(
                    [XFile(file.path, mimeType: 'application/json')],
                  );
                }
              } catch (e) {
                dismiss();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppLocalizations.of(context)!.detailExportFailed(e.toString()))),
                  );
                }
              }
            } else if (value == 'export_pdf') {
              final l = AppLocalizations.of(context)!;
              // Show format picker dialog first.
              PdfPageFormat selectedFormat = PdfPageFormat.a4;
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => StatefulBuilder(
                  builder: (ctx, setDialogState) => AlertDialog(
                    title: Text(l.detailExportPdf),
                    content: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l.pdfFormatLabel,
                            style: TextStyle(
                                fontSize: 12,
                                color: AppColors.of(ctx).textSecondary)),
                        const SizedBox(height: 10),
                        SegmentedButton<PdfPageFormat>(
                          segments: [
                            ButtonSegment(
                                value: PdfPageFormat.a4,
                                label: Text(l.pdfFormatA4)),
                            ButtonSegment(
                                value: PdfPageFormat.letter,
                                label: Text(l.pdfFormatLetter)),
                          ],
                          selected: {selectedFormat},
                          onSelectionChanged: (s) => setDialogState(
                              () => selectedFormat = s.first),
                        ),
                      ],
                    ),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: Text(l.cancel)),
                      TextButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: Text(l.export)),
                    ],
                  ),
                ),
              );
              if (confirmed != true || !context.mounted) return;
              final dismiss = _showExportLoading(context);
              try {
                final allTags = ref.read(allTagsProvider);
                final allCategories = ref.read(categoryProvider);
                final allRecipes = ref.read(recipeListProvider);
                final file = await exportRecipeToPdf(
                    recipe, allRecipes, allTags, allCategories, l,
                    pageFormat: selectedFormat,
                    scaleFactor: scaleFactor);
                dismiss();
                if (context.mounted) {
                  await Share.shareXFiles(
                      [XFile(file.path, mimeType: 'application/pdf')]);
                }
              } catch (e) {
                dismiss();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(AppLocalizations.of(context)!.detailPdfFailed(e.toString()))),
                  );
                }
              }
            } else if (value == 'duplicate') {
              final newId = generateRecipeId();
              final now = DateTime.now();
              final l = AppLocalizations.of(context)!;
              final copy = recipe.copyWith(
                id: newId,
                title: l.detailDuplicateTitleSuffix(recipe.title),
                createdAt: now,
                updatedAt: now,
              );
              if (context.mounted) context.push('/recipes/new/edit', extra: copy);
            } else if (value == 'delete') {
              final l = AppLocalizations.of(context)!;
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (_) => AlertDialog(
                  title: Text(l.detailDeleteTitle(recipe.title)),
                  content: Text(l.detailDeleteBody),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(l.cancel),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(
                        l.delete,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                  ],
                ),
              );
              if (confirmed == true && context.mounted) {
                await ref.read(recipeListProvider.notifier).delete(recipe.id);
                if (context.mounted) context.go('/recipes');
              }
            }
          },
          itemBuilder: (ctx) {
            final l = AppLocalizations.of(ctx)!;
            return [
              PopupMenuItem(value: 'add_to_plan', child: Text(l.detailAddToMealPlan)),
              PopupMenuItem(value: 'export', child: Text(l.detailExportRecipe)),
              PopupMenuItem(value: 'export_pdf', child: Text(l.detailExportPdf)),
              PopupMenuItem(value: 'duplicate', child: Text(l.detailDuplicate)),
              PopupMenuItem(
                value: 'delete',
                child: Text(l.detailDeleteMenuLabel, style: TextStyle(color: colors.error)),
              ),
            ];
          },
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: AppColors.of(context).textPrimary,
      ),
    );
  }
}

class _StandalonStepTile extends StatefulWidget {
  final int number;
  final String instruction;
  final String? imagePath;
  final bool globalImagesVisible;

  const _StandalonStepTile({
    required this.number,
    required this.instruction,
    required this.globalImagesVisible,
    this.imagePath,
  });

  @override
  State<_StandalonStepTile> createState() => _StandalonStepTileState();
}

class _StandalonStepTileState extends State<_StandalonStepTile> {
  bool _localExpanded = true;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final showImage = widget.imagePath != null &&
        widget.globalImagesVisible &&
        _localExpanded;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.06),
          border: Border(left: BorderSide(color: colors.primary, width: 3)),
          borderRadius: const BorderRadius.only(
            topRight: Radius.circular(AppRadius.strip),
            bottomRight: Radius.circular(AppRadius.strip),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${widget.number}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              widget.instruction,
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.5,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          if (widget.imagePath != null && widget.globalImagesVisible)
                            GestureDetector(
                              onTap: () => setState(() => _localExpanded = !_localExpanded),
                              child: Padding(
                                padding: const EdgeInsets.only(left: 8, top: 2),
                                child: Icon(
                                  _localExpanded
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 18,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (showImage) ...[
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(AppRadius.button),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Image.file(
                              File(widget.imagePath!),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompositeStepTile extends StatefulWidget {
  final int number;
  final String instruction;
  final String? imagePath;
  final Color? color;
  final String? sourceTitle;
  final bool globalImagesVisible;

  const _CompositeStepTile({
    required this.number,
    required this.instruction,
    required this.color,
    required this.sourceTitle,
    required this.globalImagesVisible,
    this.imagePath,
  });

  @override
  State<_CompositeStepTile> createState() => _CompositeStepTileState();
}

class _CompositeStepTileState extends State<_CompositeStepTile> {
  bool _localExpanded = true;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final badgeColor = widget.color ?? colors.primary;
    final showImage = widget.imagePath != null &&
        widget.globalImagesVisible &&
        _localExpanded;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        decoration: BoxDecoration(
          color: widget.color?.withValues(alpha: 0.06),
          border: widget.color != null
              ? Border(left: BorderSide(color: widget.color!, width: 3))
              : null,
          borderRadius: widget.color != null
              ? const BorderRadius.only(
                  topRight: Radius.circular(AppRadius.strip),
                  bottomRight: Radius.circular(AppRadius.strip),
                )
              : null,
        ),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  '${widget.number}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: badgeColor,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            widget.instruction,
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.5,
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        if (widget.imagePath != null && widget.globalImagesVisible)
                          GestureDetector(
                            onTap: () => setState(() => _localExpanded = !_localExpanded),
                            child: Padding(
                              padding: const EdgeInsets.only(left: 8, top: 2),
                              child: Icon(
                                _localExpanded
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 18,
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (widget.sourceTitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        AppLocalizations.of(context)!.detailFromComponent(widget.sourceTitle!),
                        style: TextStyle(
                          fontSize: 12,
                          color: widget.color ?? colors.textSecondary,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ),
                  if (showImage) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: Image.file(
                          File(widget.imagePath!),
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IngredientBlock extends StatelessWidget {
  final String title;
  final List<Ingredient> ingredients;
  final Color? color;
  final double scaleFactor;

  const _IngredientBlock({
    required this.title,
    required this.ingredients,
    required this.color,
    this.scaleFactor = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (color != null)
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                ),
              ),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: color != null ? colors.textPrimary : colors.textSecondary,
                fontStyle:
                    color == null ? FontStyle.italic : FontStyle.normal,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...ingredients.map((ing) {
          final l = AppLocalizations.of(context)!;
          final sep = decimalSepForLocale(
              Localizations.localeOf(context).languageCode);
          final amountStr = _buildAmountStr(ing, scaleFactor, l, sep);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 7),
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: color ?? colors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: TextStyle(
                        fontSize: 15,
                        color: colors.textPrimary,
                      ),
                      children: [
                        if (amountStr.isNotEmpty)
                          TextSpan(
                            text: '$amountStr  ',
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: color ?? colors.primary,
                            ),
                          ),
                        TextSpan(text: ing.name),
                        if (ing.note != null && ing.note!.isNotEmpty)
                          TextSpan(
                            text: '  (${ing.note})',
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.textSecondary,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        }),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ── Serving scaler widget ─────────────────────────────────────────────────────

class _ServingScaler extends StatelessWidget {
  final int target;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  const _ServingScaler({
    required this.target,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AppLocalizations.of(context)!.detailServes,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(width: 12),
        IconButton(
          icon: const Icon(Icons.remove_circle_outline),
          iconSize: 22,
          color: onDecrement != null ? colors.primary : colors.divider,
          onPressed: onDecrement,
          tooltip: AppLocalizations.of(context)!.detailDecrementServings,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
        const SizedBox(width: 10),
        Text(
          '$target',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(width: 10),
        IconButton(
          icon: const Icon(Icons.add_circle_outline),
          iconSize: 22,
          color: onIncrement != null ? colors.primary : colors.divider,
          onPressed: onIncrement,
          tooltip: AppLocalizations.of(context)!.detailIncrementServings,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
        ),
      ],
    );
  }
}

// ── Description card ─────────────────────────────────────────────────────────

class _DescriptionCard extends StatelessWidget {
  final String text;
  const _DescriptionCard({required this.text});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(AppRadius.input),
        border: Border.all(color: colors.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: colors.textPrimary,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── "Part of" back-links ──────────────────────────────────────────────────────

class _UsedInSection extends StatelessWidget {
  final List<Recipe> recipes;
  const _UsedInSection({required this.recipes});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AppLocalizations.of(context)!.detailPartOf.toUpperCase(),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colors.textSecondary,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: recipes
              .map((r) => ActionChip(
                    label: Text(r.title),
                    onPressed: () => context.push('/recipes/${r.id}'),
                    side: BorderSide(
                        color: colors.primary.withValues(alpha: 0.4)),
                    backgroundColor:
                        colors.primary.withValues(alpha: 0.06),
                    labelStyle: TextStyle(
                      fontSize: 13,
                      color: colors.primary,
                    ),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.componentChip)),
                  ))
              .toList(),
        ),
      ],
    );
  }
}

// ── Top-level helpers ─────────────────────────────────────────────────────────

VoidCallback _showExportLoading(BuildContext context) {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: Center(child: CircularProgressIndicator()),
    ),
  );
  return () {
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
    }
  };
}

String _buildAmountStr(
    Ingredient ing, double scaleFactor, AppLocalizations l,
    [String decimalSep = '.']) {
  if (ing.quantity != null) {
    final scaled = ing.quantity! * scaleFactor;
    final qtyStr = fmtQty(scaled, decimalSep: decimalSep);
    if (ing.unit != null) {
      return '$qtyStr ${localizeUnit(ing.unit!, l)}';
    }
    return qtyStr;
  }
  return '';
}
