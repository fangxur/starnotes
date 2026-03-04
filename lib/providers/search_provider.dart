// 搜索状态管理
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:aurora_notes/src/rust/api/resonance.dart' as rust;

class SearchResult {
  final int id;
  final double score;
  const SearchResult({required this.id, required this.score});
}

class SearchState {
  final bool isActive;
  final String query;
  final List<SearchResult> results;
  final bool isSearching;

  const SearchState({
    this.isActive = false,
    this.query = '',
    this.results = const [],
    this.isSearching = false,
  });

  SearchState copyWith({
    bool? isActive,
    String? query,
    List<SearchResult>? results,
    bool? isSearching,
  }) {
    return SearchState(
      isActive: isActive ?? this.isActive,
      query: query ?? this.query,
      results: results ?? this.results,
      isSearching: isSearching ?? this.isSearching,
    );
  }
}

final searchProvider =
    NotifierProvider<SearchNotifier, SearchState>(SearchNotifier.new);

class SearchNotifier extends Notifier<SearchState> {
  @override
  SearchState build() => const SearchState();

  void toggleSearch() {
    if (state.isActive) {
      clearSearch();
    } else {
      state = state.copyWith(isActive: true);
    }
  }

  Future<void> performSearch(String query) async {
    if (query.trim().isEmpty) {
      state = state.copyWith(query: '', results: [], isSearching: false);
      return;
    }
    state = state.copyWith(query: query, isSearching: true);
    try {
      final hits = await rust.searchInspirations(query: query, topK: 10);
      state = state.copyWith(
        results: hits
            .map((h) => SearchResult(id: h.id.toInt(), score: h.score))
            .toList(),
        isSearching: false,
      );
    } catch (_) {
      state = state.copyWith(results: [], isSearching: false);
    }
  }

  void clearSearch() {
    state = const SearchState();
  }
}
