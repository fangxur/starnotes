// StarChartProvider - 负责星图的节点坐标和连线状态
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:aurora_notes/models/inspiration.dart';
import 'package:aurora_notes/providers/inspiration_provider.dart';

// 星图中单个星点的数据
class StarNode {
  final int id;
  final String preview;
  final String timestamp;
  Offset position;
  double brightness; // 0.0 ~ 1.0

  StarNode({
    required this.id,
    required this.preview,
    required this.timestamp,
    required this.position,
    this.brightness = 0.8,
  });
}

// 星座连线
class StarConnection {
  final int fromId;
  final int toId;
  final double strength; // 0.0 ~ 1.0

  const StarConnection({
    required this.fromId,
    required this.toId,
    required this.strength,
  });
}

class StarChartState {
  final List<StarNode> nodes;
  final List<StarConnection> connections;
  /// Temporary connections drawn for search results (golden style).
  /// Cleared when search is dismissed.
  final List<StarConnection> searchConnections;
  final int? selectedId;
  final Set<int> highlightedIds;
  /// ID of the star that just entered the universe — drives birth animation in viewer.
  /// Null when no new star was added in the last layout pass.
  final int? newlyAddedId;

  const StarChartState({
    this.nodes = const [],
    this.connections = const [],
    this.searchConnections = const [],
    this.selectedId,
    this.highlightedIds = const {},
    this.newlyAddedId,
  });

  StarChartState copyWith({
    List<StarNode>? nodes,
    List<StarConnection>? connections,
    List<StarConnection>? searchConnections,
    int? selectedId,
    bool clearSelection = false,
    Set<int>? highlightedIds,
    int? newlyAddedId,
  }) {
    return StarChartState(
      nodes: nodes ?? this.nodes,
      connections: connections ?? this.connections,
      searchConnections: searchConnections ?? this.searchConnections,
      selectedId: clearSelection ? null : (selectedId ?? this.selectedId),
      highlightedIds: highlightedIds ?? this.highlightedIds,
      newlyAddedId: newlyAddedId ?? this.newlyAddedId,
    );
  }
}

class StarChartNotifier extends Notifier<StarChartState> {
  final _random = Random(42);

  /// Persistent map of source_id → [echo_ids] accumulated across all saves.
  /// Connections survive layout re-runs triggered by echo state changes.
  final Map<int, List<int>> _persistentEchoMap = {};

  @override
  StarChartState build() {
    // Re-layout when inspiration list changes
    ref.listen<AsyncValue<List<Inspiration>>>(inspirationsProvider, (_, next) {
      next.whenData((inspirations) => _layoutStars(inspirations));
    });
    // Re-layout when echo results arrive, and persist the new connections
    ref.listen<({int? sourceId, List<int> echoIds})>(echoStateProvider, (_, next) {
      if (next.sourceId != null && next.echoIds.isNotEmpty) {
        _persistentEchoMap[next.sourceId!] = List.from(next.echoIds);
        final inspirations = ref.read(inspirationsProvider).value ?? [];
        if (inspirations.isNotEmpty) _layoutStars(inspirations);
      }
    });
    return const StarChartState();
  }

  void _layoutStars(List<Inspiration> inspirations) {
    if (inspirations.isEmpty) {
      state = const StarChartState();
      return;
    }

    const canvasSize = 3000.0;
    final nodes = <StarNode>[];
    final n = inspirations.length;

    for (int i = 0; i < n; i++) {
      final ins = inspirations[i];
      // 黄金角螺旋：i=0 (newest) at center
      final angle = i * 2.399963;
      final radius = 60.0 * sqrt(i.toDouble() + 1);
      final x = canvasSize / 2 + radius * cos(angle) + (_random.nextDouble() - 0.5) * 30;
      final y = canvasSize / 2 + radius * sin(angle) + (_random.nextDouble() - 0.5) * 30;
      final brightness = 0.4 + 0.6 * (1.0 - (i / max(n - 1, 1)));

      nodes.add(StarNode(
        id: ins.id,
        preview: ins.preview,
        timestamp: ins.timestamp,
        position: Offset(x.clamp(50, canvasSize - 50), y.clamp(50, canvasSize - 50)),
        brightness: brightness,
      ));
    }

    // Detect a single newly added star (bulk loads don't trigger birth animation)
    final existingIds = state.nodes.map((n) => n.id).toSet();
    final newNodes = nodes.where((n) => !existingIds.contains(n.id)).toList();
    final newlyAddedId = newNodes.length == 1 ? newNodes.first.id : null;

    // Build connections from persistent echo map — deduplicated by unordered pair
    final nodeIdSet = nodes.map((n) => n.id).toSet();
    final connections = <StarConnection>[];
    final seenPairs = <String>{};

    for (final entry in _persistentEchoMap.entries) {
      if (!nodeIdSet.contains(entry.key)) continue;
      for (final echoId in entry.value) {
        if (!nodeIdSet.contains(echoId)) continue;
        final pairKey = '${min(entry.key, echoId)}-${max(entry.key, echoId)}';
        if (seenPairs.add(pairKey)) {
          connections.add(StarConnection(
            fromId: entry.key,
            toId: echoId,
            strength: 0.85,
          ));
        }
      }
    }

    state = StarChartState(
      nodes: nodes,
      connections: connections,
      searchConnections: state.searchConnections, // preserve active search lines
      newlyAddedId: newlyAddedId,
      selectedId: state.selectedId,
      highlightedIds: state.highlightedIds,
    );
  }

  /// Builds a chain of connections between [orderedIds] (ranked by relevance)
  /// and stores them as search connections.  Call with an empty list to clear.
  void setSearchConnections(List<int> orderedIds) {
    if (orderedIds.length < 2) {
      state = state.copyWith(searchConnections: []);
      return;
    }

    final nodeIdSet = state.nodes.map((n) => n.id).toSet();
    final connections = <StarConnection>[];

    for (int i = 0; i < orderedIds.length - 1; i++) {
      final fromId = orderedIds[i];
      final toId = orderedIds[i + 1];
      if (!nodeIdSet.contains(fromId) || !nodeIdSet.contains(toId)) continue;
      // Strength fades as relevance decreases down the chain
      final strength = 1.0 - (i / orderedIds.length) * 0.5;
      connections.add(StarConnection(fromId: fromId, toId: toId, strength: strength));
    }

    state = state.copyWith(searchConnections: connections);
  }

  void selectNode(int? id) {
    state = state.copyWith(selectedId: id, clearSelection: id == null);
  }

  void setHighlightedIds(Set<int> ids) {
    state = state.copyWith(highlightedIds: ids);
  }
}

final starChartProvider =
    NotifierProvider<StarChartNotifier, StarChartState>(StarChartNotifier.new);
