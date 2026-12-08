import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/tag_definitions.dart';
import '../../l10n/app_localizations.dart';
import '../../models/recipe.dart';
import '../../providers/category_providers.dart';
import '../../providers/custom_tag_providers.dart';
import '../../providers/meal_plan_providers.dart';
import '../../providers/recipe_providers.dart';
import '../../repositories/recipe_repository.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';
import '../../widgets/app_bottom_nav_bar.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/tag_chip.dart';
import '../../widgets/tag_selector_sheet.dart';
import 'widgets/recipe_list_tile.dart';

class BrowseScreen extends ConsumerStatefulWidget {
  const BrowseScreen({super.key});

  @override
  ConsumerState<BrowseScreen> createState() => _BrowseScreenState();
}

class _BrowseScreenState extends ConsumerState<BrowseScreen> {
  late final TextEditingController _searchController;
  bool _isSelecting = false;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    ref.read(recipeSearchProvider.notifier).state = '';
    super.dispose();
  }

  void _clearSearch() {
    _searchController.clear();
    ref.read(recipeSearchProvider.notifier).state = '';
  }

  void _enterSelectionMode(String firstId) {
    setState(() {
      _isSelecting = true;
      _selectedIds.add(firstId);
    });
  }

  void _exitSelectionMode() {
    setState(() {
      _isSelecting = false;
      _selectedIds.clear();
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  /// Shows a review dialog listing [initial] recipes with per-item × removal.
  /// Returns the confirmed subset, or null if cancelled.
  Future<List<Recipe>?> _showSelectionReviewDialog({
    required BuildContext context,
    required List<Recipe> initial,
    required bool isDelete,
  }) {
    return showDialog<List<Recipe>>(
      context: context,
      builder: (_) => _ReviewDialog(initial: initial, isDelete: isDelete),
    );
  }

  Future<void> _exportSelected(BuildContext context) async {
    final allRecipes = ref.read(recipeListProvider);
    final selected = allRecipes
        .where((r) => _selectedIds.contains(r.id))
        .toList();

    final confirmed = await _showSelectionReviewDialog(
      context: context,
      initial: selected,
      isDelete: false,
    );
    if (confirmed == null || !context.mounted) return;

    final ids = confirmed.map((r) => r.id).toList();
    final dismiss = _showExportLoading(context);
    try {
      final repo = ref.read(recipeRepositoryProvider);
      final allTags = ref.read(allTagsProvider);
      final allCategories = ref.read(categoryProvider);
      final json = await repo.exportToJson(ids, allTags, allCategories);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/recipes.recipea');
      await file.writeAsString(json);
      dismiss();
      if (context.mounted) {
        await Share.shareXFiles(
          [XFile(file.path, mimeType: 'application/json')],
        );
        _exitSelectionMode();
      }
    } catch (e) {
      dismiss();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context)!.browseExportFailed(e.toString()))),
        );
      }
    }
  }

  Future<void> _deleteSelected(BuildContext context) async {
    final allRecipes = ref.read(recipeListProvider);
    final selected = allRecipes
        .where((r) => _selectedIds.contains(r.id))
        .toList();

    final confirmed = await _showSelectionReviewDialog(
      context: context,
      initial: selected,
      isDelete: true,
    );
    if (confirmed == null || !context.mounted) return;

    await ref
        .read(recipeListProvider.notifier)
        .deleteAll(confirmed.map((r) => r.id).toList());
    _exitSelectionMode();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final recipes = ref.watch(filteredRecipesProvider);
    final filter = ref.watch(tagFilterProvider);
    final query = ref.watch(recipeSearchProvider);
    final allTags = ref.watch(allTagsProvider);

    final anyFilter = filter.isNotEmpty || query.isNotEmpty;

    Widget emptyState;
    if (!anyFilter) {
      emptyState = EmptyState(
        icon: Icons.menu_book_outlined,
        message: l.browseEmptyTitle,
        subMessage: l.browseEmptySubtitle,
      );
    } else if (query.isNotEmpty && filter.isEmpty) {
      emptyState = EmptyState(
        icon: Icons.search_off,
        message: l.browseSearchEmptyTitle(query),
        subMessage: l.browseSearchEmptySubtitle,
        action: TextButton(
          onPressed: _clearSearch,
          child: Text(l.browseClearSearch),
        ),
      );
    } else if (query.isEmpty && filter.isNotEmpty) {
      emptyState = EmptyState(
        icon: Icons.search_off,
        message: l.browseFilterEmptyTitle,
        subMessage: l.browseFilterEmptySubtitle,
        action: TextButton(
          onPressed: () => ref.read(tagFilterProvider.notifier).clear(),
          child: Text(l.browseClearFilters),
        ),
      );
    } else {
      emptyState = EmptyState(
        icon: Icons.search_off,
        message: l.noRecipesFound,
        subMessage: l.browseNoRecipesFoundSubtitle,
        action: TextButton(
          onPressed: () {
            _clearSearch();
            ref.read(tagFilterProvider.notifier).clear();
          },
          child: Text(l.browseClearAll),
        ),
      );
    }

    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      appBar: _isSelecting
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: _exitSelectionMode,
                tooltip: l.cancel,
              ),
              title: Text(
                l.browseSelectionCount(_selectedIds.length),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              actions: [
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'export') _exportSelected(context);
                    if (value == 'delete') _deleteSelected(context);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'export',
                      enabled: _selectedIds.isNotEmpty,
                      child: Row(children: [
                        const Icon(Icons.file_upload_outlined, size: 20),
                        const SizedBox(width: 12),
                        Text(l.browseExportSelected),
                      ]),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      enabled: _selectedIds.isNotEmpty,
                      child: Row(children: [
                        Icon(Icons.delete_outline, size: 20, color: colors.error),
                        const SizedBox(width: 12),
                        Text(l.browseDeleteSelected,
                            style: TextStyle(color: colors.error)),
                      ]),
                    ),
                  ],
                ),
              ],
            )
          : AppBar(
              title: Text(
                l.navRecipes,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              actions: [
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'export') _exportAll(context, ref);
                    if (value == 'import') _importRecipes(context, ref);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'export',
                      child: Row(
                        children: [
                          const Icon(Icons.file_upload_outlined, size: 20),
                          const SizedBox(width: 12),
                          Text(l.browseExportBackup),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'import',
                      child: Row(
                        children: [
                          const Icon(Icons.file_download_outlined, size: 20),
                          const SizedBox(width: 12),
                          Text(l.browseImportRecipes),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
      bottomNavigationBar: const AppBottomNavBar(currentIndex: 0),
      floatingActionButton: _isSelecting
          ? null
          : FloatingActionButton(
              onPressed: () => context.push('/recipes/new/edit'),
              tooltip: l.create,
              child: const Icon(Icons.add),
            ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SearchField(
                  controller: _searchController,
                  query: query,
                  onChanged: (value) =>
                      ref.read(recipeSearchProvider.notifier).state = value,
                  onClear: _clearSearch,
                ),
                _TagFilterBar(
                  filter: filter,
                  allTags: allTags,
                  sort: ref.watch(recipeSortProvider),
                  onAddTags: () => showTagSelectorSheet(
                    context: context,
                    currentFilter: filter,
                    onChanged: (f) =>
                        ref.read(tagFilterProvider.notifier).setBoth(f),
                  ),
                  onRemoveIncluded: (id) =>
                      ref.read(tagFilterProvider.notifier).toggleIncluded(id),
                  onRemoveExcluded: (id) =>
                      ref.read(tagFilterProvider.notifier).toggleExcluded(id),
                  onClear: () => ref.read(tagFilterProvider.notifier).clear(),
                  onSort: (opt) =>
                      ref.read(recipeSortProvider.notifier).state = opt,
                ),
              ],
            ),
            const Divider(height: 1),
            Expanded(
              child: recipes.isEmpty
                  ? emptyState
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: recipes.length,
                      itemBuilder: (context, index) {
                        final recipe = recipes[index];
                        return RecipeListTile(
                          recipe: recipe,
                          isSelecting: _isSelecting,
                          isSelected: _selectedIds.contains(recipe.id),
                          onTap: _isSelecting
                              ? () => _toggleSelection(recipe.id)
                              : () => context.go('/recipes/${recipe.id}'),
                          onLongPress: _isSelecting
                              ? null
                              : () => _enterSelectionMode(recipe.id),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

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

Future<void> _exportAll(BuildContext context, WidgetRef ref) async {
  final l = AppLocalizations.of(context)!;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(l.browseExportBackupTitle),
      content: Text(l.browseExportBackupBody),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(l.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l.export),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  final dismiss = _showExportLoading(context);
  try {
    final repo = ref.read(recipeRepositoryProvider);
    final allTags = ref.read(allTagsProvider);
    final allCategories = ref.read(categoryProvider);
    final mealPlan = ref.read(mealPlanProvider);
    final json = await repo.exportToJson(
      [],
      allTags,
      allCategories,
      mealPlanHistory: mealPlan.daySlots,
    );
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/database.recipea');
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
      final l2 = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l2.browseExportFailed(e.toString()))),
      );
    }
  }
}

Future<void> _importRecipes(BuildContext context, WidgetRef ref) async {
  final picked = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['recipea', 'json'],
  );
  if (picked == null) return;
  final path = picked.files.single.path;
  if (path == null) return;

  String jsonString;
  ImportResult result;
  try {
    jsonString = await File(path).readAsString();
    result = await ref.read(recipeRepositoryProvider).importFromJson(jsonString);
  } catch (e) {
    if (context.mounted) {
      final l = AppLocalizations.of(context)!;
      final msg = e is FormatException ? e.message : l.browseImportFailed;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
    return;
  }

  int totalImported = result.imported;

  if (result.conflicts.isNotEmpty && context.mounted) {
    final l = AppLocalizations.of(context)!;
    final replace = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.browseDuplicatesTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.browseDuplicatesExist(result.conflicts.length)),
            const SizedBox(height: 8),
            ...result.conflicts.map(
              (t) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $t',
                    style: const TextStyle(fontWeight: FontWeight.w500)),
              ),
            ),
            const SizedBox(height: 12),
            Text(l.browseDuplicatesReplace),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.skip),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.replace),
          ),
        ],
      ),
    );
    if (replace == true && context.mounted) {
      await ref
          .read(recipeRepositoryProvider)
          .forceImport(jsonString, result.conflictIds);
      totalImported += result.conflicts.length;
    }
  }

  if (result.categories.isNotEmpty) {
    await ref.read(categoryRepositoryProvider).mergeAll(result.categories);
    ref.read(categoryProvider.notifier).refresh();
  }
  if (result.customTags.isNotEmpty) {
    ref.read(customTagRepositoryProvider).mergeAll(result.customTags);
    ref.read(customTagsProvider.notifier).refresh();
  }

  ref.read(recipeListProvider.notifier).refresh();

  if (result.mealPlanHistory != null) {
    ref.read(mealPlanProvider.notifier).mergeHistory(result.mealPlanHistory!);
  }

  if (context.mounted) {
    final l = AppLocalizations.of(context)!;
    final msg = totalImported == 0
        ? l.browseImportNothingNew
        : l.browseImportedCount(totalImported);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  const _SearchField({
    required this.controller,
    required this.query,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        autofocus: false,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: l.browseSearchHint,
          hintStyle: TextStyle(color: colors.textSecondary, fontSize: 14),
          prefixIcon: Icon(Icons.search, size: 20, color: colors.textSecondary),
          suffixIcon: query.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  color: colors.textSecondary,
                  onPressed: onClear,
                  tooltip: AppLocalizations.of(context)!.clear,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                )
              : null,
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          filled: true,
          fillColor: colors.background,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.input),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.input),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.input),
            borderSide: BorderSide(color: colors.primary, width: 1.5),
          ),
        ),
      ),
    );
  }
}

class _TagFilterBar extends StatelessWidget {
  final TagFilterState filter;
  final List<TagDefinition> allTags;
  final SortOption sort;
  final VoidCallback onAddTags;
  final void Function(String) onRemoveIncluded;
  final void Function(String) onRemoveExcluded;
  final VoidCallback onClear;
  final void Function(SortOption) onSort;

  const _TagFilterBar({
    required this.filter,
    required this.allTags,
    required this.sort,
    required this.onAddTags,
    required this.onRemoveIncluded,
    required this.onRemoveExcluded,
    required this.onClear,
    required this.onSort,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: filter.isEmpty
                ? Row(
                    children: [
                      Icon(Icons.filter_list, size: 18, color: colors.textSecondary),
                      const SizedBox(width: 8),
                      Text(
                        l.browseFilterHint,
                        style: TextStyle(color: colors.textSecondary, fontSize: 14),
                      ),
                    ],
                  )
                : SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final id in filter.included)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Builder(builder: (context) {
                              final tag = tagByIdAll(id, allTags);
                              if (tag == null) return const SizedBox.shrink();
                              return TagChip(
                                tag: tag,
                                isSelected: true,
                                showRemove: true,
                                onTap: () => onRemoveIncluded(id),
                              );
                            }),
                          ),
                        for (final id in filter.excluded)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: Builder(builder: (context) {
                              final tag = tagByIdAll(id, allTags);
                              if (tag == null) return const SizedBox.shrink();
                              return TagChip(
                                tag: tag,
                                isExcluded: true,
                                showRemove: true,
                                onTap: () => onRemoveExcluded(id),
                              );
                            }),
                          ),
                      ],
                    ),
                  ),
          ),
          const SizedBox(width: 8),
          PopupMenuButton<SortOption>(
            tooltip: AppLocalizations.of(context)!.browseSortTooltip,
            padding: EdgeInsets.zero,
            onSelected: onSort,
            itemBuilder: (_) => [
              _sortMenuItem(SortOption.titleAsc,       l.sortTitleAsc,       sort, colors),
              _sortMenuItem(SortOption.titleDesc,      l.sortTitleDesc,      sort, colors),
              _sortMenuItem(SortOption.newestFirst,    l.sortNewestFirst,    sort, colors),
              _sortMenuItem(SortOption.oldestFirst,    l.sortOldestFirst,    sort, colors),
              _sortMenuItem(SortOption.lastCookedDesc, l.sortLastCookedDesc, sort, colors),
              _sortMenuItem(SortOption.lastCookedAsc,  l.sortLastCookedAsc,  sort, colors),
            ],
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(AppRadius.button),
              ),
              child: Icon(Icons.sort, size: 18, color: colors.primary),
            ),
          ),
          const SizedBox(width: 8),
          Tooltip(
            message: AppLocalizations.of(context)!.browseFilterTooltip,
            child: GestureDetector(
              onTap: onAddTags,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
                child: Icon(Icons.tune, size: 18, color: colors.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

PopupMenuItem<SortOption> _sortMenuItem(
    SortOption opt, String label, SortOption current, AppColors colors) =>
    PopupMenuItem(
      value: opt,
      child: Row(
        children: [
          Expanded(child: Text(label)),
          if (current == opt)
            Icon(Icons.check, size: 16, color: colors.primary),
        ],
      ),
    );

Widget _recipePlaceholder(AppColors colors) => Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.button),
      ),
      child: Icon(Icons.restaurant_outlined,
          size: 20, color: colors.primary.withValues(alpha: 0.4)),
    );

class _ReviewDialog extends StatefulWidget {
  final List<Recipe> initial;
  final bool isDelete;

  const _ReviewDialog({required this.initial, required this.isDelete});

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  late List<Recipe> _pending;

  @override
  void initState() {
    super.initState();
    _pending = List<Recipe>.from(widget.initial);
  }

  void _remove(int index) {
    setState(() => _pending.removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final colors = AppColors.of(context);
    return AlertDialog(
      title: Text(
        widget.isDelete
            ? l.browseDeleteSelectedTitle(_pending.length)
            : l.browseExportSelectedTitle(_pending.length),
      ),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 320),
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: _pending.length,
          itemBuilder: (_, i) {
            final recipe = _pending[i];
            return ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
              leading: recipe.imagePath != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(AppRadius.button),
                      child: Image.file(
                        File(recipe.imagePath!),
                        width: 40,
                        height: 40,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            _recipePlaceholder(colors),
                      ),
                    )
                  : _recipePlaceholder(colors),
              title: Text(recipe.title, style: const TextStyle(fontSize: 14)),
              trailing: GestureDetector(
                onTap: () => _remove(i),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Icon(Icons.close, size: 16, color: colors.textSecondary),
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        TextButton(
          onPressed: _pending.isEmpty
              ? null
              : () => Navigator.pop(context, List<Recipe>.from(_pending)),
          child: Text(
            widget.isDelete ? l.delete : l.browseExportSelected,
            style: TextStyle(
              color: _pending.isEmpty
                  ? null
                  : widget.isDelete
                      ? colors.error
                      : colors.primary,
            ),
          ),
        ),
      ],
    );
  }
}
