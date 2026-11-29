import 'package:pivote/features/video/data/models/channel.dart';

/// Motor puro para ordenar canales según el uso del usuario y conservar el orden
/// por defecto de Firestore en canales que todavía no fueron reproducidos.
class ChannelRankingService {
  ChannelRankingService._();

  /// Ordena [channels] ubicando arriba los canales con uso registrado
  /// (por vistas, último acceso o lista [savedOrder] guardada en la nube),
  /// y preservando el orden por defecto (`order` ascendente) para los demás.
  static List<Channel> sortChannels(
    List<Channel> channels, {
    required Map<String, int> viewCounts,
    required Map<String, int> lastViewed,
    List<String> savedOrder = const [],
  }) {
    final savedRank = <String, int>{};
    for (var i = 0; i < savedOrder.length; i++) {
      final id = savedOrder[i].trim();
      if (id.isNotEmpty) {
        savedRank.putIfAbsent(id, () => i);
      }
    }

    final sorted = List<Channel>.from(channels);
    sorted.sort((a, b) {
      final aCount = viewCounts[a.id] ?? 0;
      final bCount = viewCounts[b.id] ?? 0;
      final aHasSaved = savedRank.containsKey(a.id);
      final bHasSaved = savedRank.containsKey(b.id);
      final aUsed = aCount > 0 || aHasSaved;
      final bUsed = bCount > 0 || bHasSaved;

      // Regla 1: Canales con uso siempre van arriba de canales sin uso.
      if (aUsed != bUsed) {
        return aUsed ? -1 : 1;
      }

      // Regla 2: Ambos tienen uso.
      if (aUsed) {
        if (aCount != bCount) {
          return bCount.compareTo(aCount);
        }

        final aLast = lastViewed[a.id] ?? 0;
        final bLast = lastViewed[b.id] ?? 0;
        if (aLast != bLast) {
          return bLast.compareTo(aLast);
        }

        if (aHasSaved || bHasSaved) {
          final aIdx = savedRank[a.id] ?? 1 << 30;
          final bIdx = savedRank[b.id] ?? 1 << 30;
          if (aIdx != bIdx) {
            return aIdx.compareTo(bIdx);
          }
        }
      }

      // Regla 3: Orden por defecto de Firestore y desempate alfabético.
      if (a.order != b.order) {
        return a.order.compareTo(b.order);
      }

      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return sorted;
  }

  /// Construye la lista persistible de IDs ordenada por uso descendente.
  static List<String> buildPersistedOrder({
    required Map<String, int> viewCounts,
    required Map<String, int> lastViewed,
    int maxItems = 200,
  }) {
    if (maxItems <= 0) return const [];

    final entries = viewCounts.entries.where((e) => e.value > 0).toList();
    entries.sort((a, b) {
      final countCmp = b.value.compareTo(a.value);
      if (countCmp != 0) return countCmp;

      final aLast = lastViewed[a.key] ?? 0;
      final bLast = lastViewed[b.key] ?? 0;
      final lastCmp = bLast.compareTo(aLast);
      if (lastCmp != 0) return lastCmp;

      return a.key.compareTo(b.key);
    });

    if (entries.length > maxItems) {
      return entries.take(maxItems).map((e) => e.key).toList();
    }
    return entries.map((e) => e.key).toList();
  }
}
