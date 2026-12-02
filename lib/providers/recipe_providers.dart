import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../models/recipe.dart';
import '../repositories/recipe_repository.dart';
import 'meal_plan_providers.dart';

// ── Repository ────────────────────────────────────────────────────────────────

final recipeRepositoryProvider = Provider<RecipeRepository>(
  (_) => RecipeRepository(),
);

// ── Recipe list ───────────────────────────────────────────────────────────────

class RecipeListNotifier extends StateNotifier<List<Recipe>> {
  final RecipeRepository _repo;

  RecipeListNotifier(this._repo) : super(_repo.getAll());

  void refresh() => state = _repo.getAll();

  Future<void> save(Recipe recipe) async {
    await _repo.save(recipe);
    refresh();
  }

  Future<void> delete(String id) async {
    await _repo.delete(id);
    refresh();
  }

  Future<void> deleteAll(List<String> ids) async {
    for (final id in ids) {
      await _repo.delete(id);
    }
    refresh();
  }
}

final recipeListProvider =
    StateNotifierProvider<RecipeListNotifier, List<Recipe>>(
  (ref) => RecipeListNotifier(ref.watch(recipeRepositoryProvider)),
);

// ── Tag filter ────────────────────────────────────────────────────────────────

class TagFilterState {
  final Set<String> included;
  final Set<String> excluded;

  const TagFilterState({
    this.included = const {},
    this.excluded = const {},
  });

  bool get isEmpty => included.isEmpty && excluded.isEmpty;
  bool get isNotEmpty => !isEmpty;

  TagFilterState copyWith({
    Set<String>? included,
    Set<String>? excluded,
  }) =>
      TagFilterState(
        included: included ?? this.included,
        excluded: excluded ?? this.excluded,
      );

  @override
  bool operator ==(Object other) =>
      other is TagFilterState &&
      _setEquals(included, other.included) &&
      _setEquals(excluded, other.excluded);

  @override
  int get hashCode => Object.hash(
        Object.hashAllUnordered(included),
        Object.hashAllUnordered(excluded),
      );
}

bool _setEquals(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

class TagFilterNotifier extends StateNotifier<TagFilterState> {
  TagFilterNotifier() : super(const TagFilterState());

  void toggleIncluded(String tagId) {
    final nextIncluded = Set<String>.from(state.included);
    final nextExcluded = Set<String>.from(state.excluded);
    if (nextIncluded.contains(tagId)) {
      nextIncluded.remove(tagId);
    } else {
      nextIncluded.add(tagId);
      nextExcluded.remove(tagId);
    }
    state = TagFilterState(included: nextIncluded, excluded: nextExcluded);
  }

  void toggleExcluded(String tagId) {
    final nextIncluded = Set<String>.from(state.included);
    final nextExcluded = Set<String>.from(state.excluded);
    if (nextExcluded.contains(tagId)) {
      nextExcluded.remove(tagId);
    } else {
      nextExcluded.add(tagId);
      nextIncluded.remove(tagId);
    }
    state = TagFilterState(included: nextIncluded, excluded: nextExcluded);
  }

  void setBoth(TagFilterState filter) => state = filter;

  void clear() => state = const TagFilterState();
}

final tagFilterProvider =
    StateNotifierProvider<TagFilterNotifier, TagFilterState>(
  (_) => TagFilterNotifier(),
);

// ── Name search ───────────────────────────────────────────────────────────────

final recipeSearchProvider = StateProvider<String>((_) => '');

// ── Sort ──────────────────────────────────────────────────────────────────────

enum SortOption { titleAsc, titleDesc, newestFirst, oldestFirst, lastCookedDesc, lastCookedAsc }

final recipeSortProvider =
    StateProvider<SortOption>((_) => SortOption.titleAsc);

// ── Filtered recipes (derived) ────────────────────────────────────────────────

final filteredRecipesProvider = Provider<List<Recipe>>((ref) {
  final recipes = ref.watch(recipeListProvider);
  final filter = ref.watch(tagFilterProvider);
  final query = ref.watch(recipeSearchProvider).trim().toLowerCase();
  final sort = ref.watch(recipeSortProvider);
  final cookedMap = ref.watch(lastCookedMapProvider);

  var result = recipes;

  if (query.isNotEmpty) {
    result = result
        .where((r) => r.title.toLowerCase().contains(query))
        .toList();
  }

  if (filter.isNotEmpty) {
    result = result.where((r) {
      if (filter.included.isNotEmpty &&
          !filter.included.every((t) => r.tagIds.contains(t))) {
        return false;
      }
      if (filter.excluded.isNotEmpty &&
          filter.excluded.any((t) => r.tagIds.contains(t))) {
        return false;
      }
      return true;
    }).toList();
  }

  final sorted = [...result];
  sorted.sort((a, b) => switch (sort) {
    SortOption.titleAsc      => a.title.compareTo(b.title),
    SortOption.titleDesc     => b.title.compareTo(a.title),
    SortOption.newestFirst   => b.createdAt.compareTo(a.createdAt),
    SortOption.oldestFirst   => a.createdAt.compareTo(b.createdAt),
    SortOption.lastCookedDesc => _compareByLastCooked(a, b, cookedMap, descending: true),
    SortOption.lastCookedAsc  => _compareByLastCooked(a, b, cookedMap, descending: false),
  });
  return sorted;
});

int _compareByLastCooked(
  Recipe a,
  Recipe b,
  Map<String, DateTime> cookedMap, {
  required bool descending,
}) {
  final aDate = cookedMap[a.id];
  final bDate = cookedMap[b.id];
  if (aDate == null && bDate == null) return a.title.compareTo(b.title);
  if (aDate == null) return descending ? 1 : -1;
  if (bDate == null) return descending ? -1 : 1;
  final cmp = descending ? bDate.compareTo(aDate) : aDate.compareTo(bDate);
  return cmp != 0 ? cmp : a.title.compareTo(b.title);
}

// ── Recipe map (id → recipe) ──────────────────────────────────────────────────

final recipeMapProvider = Provider<Map<String, Recipe>>((ref) {
  final recipes = ref.watch(recipeListProvider);
  return {for (final r in recipes) r.id: r};
});

final recipeByIdProvider = Provider.family<Recipe?, String>((ref, id) {
  return ref.watch(recipeMapProvider)[id];
});

// ── New recipe ID generator ───────────────────────────────────────────────────

const _uuid = Uuid();

String generateRecipeId() => _uuid.v4();
