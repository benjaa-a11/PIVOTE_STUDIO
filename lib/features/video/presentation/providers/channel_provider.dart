import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:pivote/core/services/firebase_service.dart';
import 'package:pivote/core/services/image_cache_helper.dart';
import 'package:pivote/core/theme/theme_provider.dart';
import 'package:pivote/features/auth/data/services/auth_service.dart';
import 'package:pivote/features/favorites/data/services/viewing_history_service.dart';
import 'package:pivote/features/home/data/services/search_service.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/channel_ranking_service.dart';

class ChannelProvider extends ChangeNotifier {
  List<Channel> _channels = [];
  List<Channel> _filteredChannels = [];
  String _searchQuery = '';
  String _selectedCategory = 'Todos';
  bool _isLoading = false;
  bool _isDarkMode = true;
  bool _isInitialized = false;
  bool _disposed = false;
  Map<String, int> _viewCounts = {};
  Map<String, int> _lastViewed = {};
  List<String> _savedChannelOrder = [];
  Timer? _refreshTimer;
  List<Channel>? _cachedVisibleChannels;
  List<Channel>? _cachedSortedChannels;
  List<Channel>? _cachedAllSortedChannels;
  List<String>? _cachedCategories;
  bool _needsResort = true;

  ChannelProvider(ThemeProvider themeProvider) {
    _isDarkMode = themeProvider.isDarkMode;
    // No consultar Firestore antes de autenticar: las reglas exigen `esActivo()`.
    // `_AuthenticationWrapper` invoca `loadChannelsFromFirestore()` al validar acceso.
    _setupPeriodicRefresh();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Limpia canales y métricas en memoria al cerrar sesión o ser revocado.
  void clearOnLogout() {
    _channels = [];
    _filteredChannels = [];
    _searchQuery = '';
    _selectedCategory = 'Todos';
    _viewCounts = {};
    _lastViewed = {};
    _savedChannelOrder = [];
    _cachedVisibleChannels = null;
    _cachedSortedChannels = null;
    _cachedAllSortedChannels = null;
    _cachedCategories = null;
    _needsResort = true;
    _isLoading = false;
    _isInitialized = false;
    _safeNotify();
  }

  void _setupPeriodicRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(minutes: 5), (timer) {
      if (_isInitialized && AuthService.currentUserId != null) {
        unawaited(_loadViewCounts());
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _refreshTimer?.cancel();
    super.dispose();
  }

  List<Channel> get channels {
    final cached = _cachedSortedChannels;
    if (!_needsResort && cached != null) {
      return cached;
    }

    final source = (_filteredChannels.isEmpty &&
            _searchQuery.isEmpty &&
            _selectedCategory == 'Todos')
        ? _channels
        : _filteredChannels;

    final sorted = _sortChannelsByViewCount(_getVisibleChannels(source));
    _cachedSortedChannels = sorted;
    _needsResort = false;
    return sorted;
  }

  List<Channel> _sortChannelsByViewCount(List<Channel> channels) {
    return ChannelRankingService.sortChannels(
      channels,
      viewCounts: _viewCounts,
      lastViewed: _lastViewed,
      savedOrder: _savedChannelOrder,
    );
  }

  Future<void> _loadViewCounts() async {
    try {
      final results = await Future.wait<dynamic>([
        ViewingHistoryService.getAllViewCounts(),
        ViewingHistoryService.getAllLastViewed(),
        ViewingHistoryService.getPersistedChannelOrder(),
      ]);
      if (_disposed) return;
      _viewCounts = results[0] as Map<String, int>;
      _lastViewed = results[1] as Map<String, int>;
      _savedChannelOrder = results[2] as List<String>;
      _cachedAllSortedChannels = null;
      _needsResort = true;
      _safeNotify();
    } catch (e) {
      debugPrint('Error loading view counts: $e');
    }
  }

  bool get isLoading => _isLoading;
  bool get isInitialized => _isInitialized;
  bool get isDarkMode => _isDarkMode;

  List<String> get categories {
    final cached = _cachedCategories;
    if (cached != null) return cached;
    final cats =
        _getVisibleChannels(_channels).map((c) => c.category).toSet().toList();
    cats.insert(0, 'Todos');
    _cachedCategories = cats;
    return cats;
  }

  String get searchQuery => _searchQuery;
  String get selectedCategory => _selectedCategory;

  Future<void> loadChannelsFromFirestore() async {
    // 1. Hidratación ultrarrápida desde caché local de Firestore (~10 ms)
    bool hydratedFromCache = false;
    if (!kIsWeb && _channels.isEmpty) {
      try {
        final results = await Future.wait<dynamic>([
          FirebaseService.channelsCollection.get(
            const GetOptions(source: Source.cache),
          ),
          ViewingHistoryService.getAllViewCounts(),
          ViewingHistoryService.getAllLastViewed(),
          ViewingHistoryService.getPersistedChannelOrder(),
        ]);
        if (_disposed) return;
        final cachedSnap = results[0] as QuerySnapshot;
        if (cachedSnap.docs.isNotEmpty) {
          _viewCounts = results[1] as Map<String, int>;
          _lastViewed = results[2] as Map<String, int>;
          _savedChannelOrder = results[3] as List<String>;
          _channels = cachedSnap.docs.map((doc) {
            final data = doc.data() as Map<String, dynamic>;
            return Channel.fromJson(data);
          }).toList();
          _cachedVisibleChannels = null;
          _cachedAllSortedChannels = null;
          _cachedCategories = null;
          _needsResort = true;
          _applyFilters();
          _isInitialized = true;
          _isLoading = false;
          hydratedFromCache = true;
          _safeNotify();
        }
      } catch (_) {}
    }

    if (!hydratedFromCache) {
      _isLoading = true;
      _isInitialized = false;
      _safeNotify();
    }

    // 2. Sincronización fresca desde el servidor en segundo plano
    try {
      final snapshot = await FirebaseService.channelsCollection
          .get(
            const GetOptions(
              source: kIsWeb ? Source.serverAndCache : Source.server,
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (_disposed) return;

      // Si ya hidratamos métricas locales junto al caché, no volvemos a leerlas.
      if (!hydratedFromCache) {
        final countsResults = await Future.wait<dynamic>([
          ViewingHistoryService.getAllViewCounts(),
          ViewingHistoryService.getAllLastViewed(),
          ViewingHistoryService.getPersistedChannelOrder(),
        ]);
        if (_disposed) return;

        _viewCounts = countsResults[0] as Map<String, int>;
        _lastViewed = countsResults[1] as Map<String, int>;
        _savedChannelOrder = countsResults[2] as List<String>;
      }

      final freshChannels = snapshot.docs.map((doc) {
        final data = doc.data() as Map<String, dynamic>;
        return Channel.fromJson(data);
      }).toList();

      final unchangedFromCache =
          hydratedFromCache && _areChannelListsEquivalent(_channels, freshChannels);

      _channels = freshChannels;
      _cachedVisibleChannels = null;
      _cachedAllSortedChannels = null;
      _cachedCategories = null;

      debugPrint('📺 Canales sincronizados: ${_channels.length}');

      _needsResort = true;
      _applyFilters();
      _isInitialized = true;

      // Pre-cargar logos de canales en background con cola controlada
      _warmUpChannelLogos();

      if (unchangedFromCache) {
        _isLoading = false;
        return;
      }
    } catch (e) {
      debugPrint('❌ ChannelProvider: Error cargando canales: $e');
      _isInitialized = true;
    } finally {
      if (_isLoading || !hydratedFromCache) {
        _isLoading = false;
        _safeNotify();
      } else {
        _isLoading = false;
      }
    }
  }

  static bool _areChannelListsEquivalent(List<Channel> a, List<Channel> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final x = a[i];
      final y = b[i];
      if (x.id != y.id ||
          x.name != y.name ||
          x.category != y.category ||
          x.isHidden != y.isHidden ||
          x.streamUrl.length != y.streamUrl.length) {
        return false;
      }
      if (x.streamUrl.isNotEmpty &&
          x.streamUrl.first.url != y.streamUrl.first.url) {
        return false;
      }
    }
    return true;
  }

  /// Pre-carga los logos de los primeros canales para arranque rápido
  void _warmUpChannelLogos() {
    try {
      final logoUrls = <String>{};
      for (final channel in _channels) {
        if (channel.logoUrl.isNotEmpty) {
          logoUrls.addAll(channel.logoUrl
              .where((u) => u.isNotEmpty && u.startsWith('http')));
        }
      }
      ImageCacheHelper.warmUpCache(logoUrls.toList(), isLogos: true);
    } catch (e) {
      debugPrint('Error in channel logo warm-up: $e');
    }
  }

  List<Channel> getRelatedChannels(Channel channel, {int limit = 4}) {
    final relatedChannels = _getVisibleChannels(_channels)
        .where((c) => c.category == channel.category && c.id != channel.id)
        .take(limit)
        .toList();

    return relatedChannels;
  }

  void setSearchQuery(String query) {
    _searchQuery = query.toLowerCase();
    _needsResort = true;
    _applyFilters();
    _safeNotify();
  }

  void setSelectedCategory(String category) {
    _selectedCategory = category;
    _needsResort = true;
    _applyFilters();
    _safeNotify();
  }

  void setDarkMode(bool isDarkMode) {
    if (_isDarkMode == isDarkMode) return;
    _isDarkMode = isDarkMode;
    _safeNotify();
  }

  void _applyFilters() {
    if (_searchQuery.isEmpty && _selectedCategory == 'Todos') {
      _filteredChannels = [];
      return;
    }

    List<Channel> channelsToFilter = _getVisibleChannels(_channels);

    if (_selectedCategory != 'Todos') {
      channelsToFilter = channelsToFilter
          .where((channel) => channel.category == _selectedCategory)
          .toList();
    }

    if (_searchQuery.isNotEmpty) {
      _filteredChannels = SearchService.searchChannels(
        channelsToFilter,
        _searchQuery,
        minSimilarity: 30.0,
      );
    } else {
      _filteredChannels = channelsToFilter;
    }
  }

  List<Channel> _getVisibleChannels(List<Channel> channels) {
    if (identical(channels, _channels)) {
      return _cachedVisibleChannels ??=
          _channels.where((channel) => !channel.isHidden).toList();
    }
    return channels.where((channel) => !channel.isHidden).toList();
  }

  List<Channel> get allChannels {
    final cached = _cachedAllSortedChannels;
    if (cached != null) return cached;
    final sorted =
        _sortChannelsByViewCount(List<Channel>.from(_getVisibleChannels(_channels)));
    _cachedAllSortedChannels = sorted;
    return sorted;
  }

  Future<void> refreshViewCounts() async {
    await _loadViewCounts();
  }

  Channel? getChannelById(String id) {
    try {
      return _channels.firstWhere((channel) => channel.id == id);
    } catch (e) {
      debugPrint('⚠️ ChannelProvider: Canal no encontrado con ID: "$id"');
      return null;
    }
  }

  void clearFilters() {
    _searchQuery = '';
    _selectedCategory = 'Todos';
    _filteredChannels = [];
    _needsResort = true;
    _safeNotify();
  }

  Future<void> recordView(Channel channel, {bool notify = true}) async {
    // 1. Update local state immediately
    final now = DateTime.now().millisecondsSinceEpoch;
    _viewCounts[channel.id] = (_viewCounts[channel.id] ?? 0) + 1;
    _lastViewed[channel.id] = now;
    _savedChannelOrder = ChannelRankingService.buildPersistedOrder(
      viewCounts: _viewCounts,
      lastViewed: _lastViewed,
    );
    _cachedAllSortedChannels = null;
    _needsResort = true;
    if (notify) {
      _safeNotify();
    }

    // 2. Persist to storage & cloud
    await ViewingHistoryService.trackChannelView(channel.id);

    debugPrint(
        '📈 Canal registrado: ${channel.name} (Vistas: ${_viewCounts[channel.id]})');
  }

  void notifyPendingResort() {
    if (_needsResort) {
      _safeNotify();
    }
  }

  void searchChannels(String query) {
    setSearchQuery(query);
    if (query.trim().isNotEmpty) {
      SearchService.saveSearchQuery(query);
    }
  }

  void filterByCategory(String category) {
    setSelectedCategory(category);
  }
}
