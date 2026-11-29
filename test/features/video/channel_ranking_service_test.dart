import 'package:flutter_test/flutter_test.dart';
import 'package:pivote/features/video/data/models/channel.dart';
import 'package:pivote/features/video/data/services/channel_ranking_service.dart';

Channel _makeChannel({
  required String id,
  required String name,
  int order = 999,
  String category = 'General',
}) {
  return Channel(
    id: id,
    name: name,
    category: category,
    logoUrl: const [],
    streamUrl: const [],
    description: '',
    order: order,
  );
}

void main() {
  group('ChannelRankingService.sortChannels', () {
    test('sin historial conserva el orden por defecto de Firestore y luego nombre',
        () {
      final channels = [
        _makeChannel(id: 'c3', name: 'Canal C', order: 3),
        _makeChannel(id: 'c1', name: 'Canal A', order: 1),
        _makeChannel(id: 'c2b', name: 'Canal B2', order: 2),
        _makeChannel(id: 'c2a', name: 'Canal B1', order: 2),
      ];

      final sorted = ChannelRankingService.sortChannels(
        channels,
        viewCounts: const {},
        lastViewed: const {},
      );

      expect(sorted.map((c) => c.id).toList(), ['c1', 'c2a', 'c2b', 'c3']);
    });

    test(
        'canales más usados suben por encima de canales sin uso sin importar order por defecto',
        () {
      final channels = [
        _makeChannel(id: 'default1', name: 'Primero Default', order: 1),
        _makeChannel(id: 'default2', name: 'Segundo Default', order: 2),
        _makeChannel(id: 'used_low', name: 'Usado Poco', order: 50),
        _makeChannel(id: 'used_high', name: 'Usado Mucho', order: 120),
      ];

      final sorted = ChannelRankingService.sortChannels(
        channels,
        viewCounts: const {'used_low': 2, 'used_high': 9},
        lastViewed: const {'used_low': 1000, 'used_high': 900},
      );

      expect(
        sorted.map((c) => c.id).toList(),
        ['used_high', 'used_low', 'default1', 'default2'],
      );
    });

    test('desempata por último acceso más reciente cuando las vistas empatan',
        () {
      final channels = [
        _makeChannel(id: 'a', name: 'Canal A', order: 1),
        _makeChannel(id: 'b', name: 'Canal B', order: 2),
        _makeChannel(id: 'c', name: 'Canal C', order: 3),
      ];

      final sorted = ChannelRankingService.sortChannels(
        channels,
        viewCounts: const {'a': 4, 'b': 4, 'c': 4},
        lastViewed: const {'a': 100, 'b': 300, 'c': 200},
      );

      expect(sorted.map((c) => c.id).toList(), ['b', 'c', 'a']);
    });

    test('usa savedOrder como respaldo cuando viewCounts aún está vacío', () {
      final channels = [
        _makeChannel(id: 'ch1', name: 'Uno', order: 1),
        _makeChannel(id: 'ch2', name: 'Dos', order: 2),
        _makeChannel(id: 'ch3', name: 'Tres', order: 3),
      ];

      final sorted = ChannelRankingService.sortChannels(
        channels,
        viewCounts: const {},
        lastViewed: const {},
        savedOrder: const ['ch3', 'ch2'],
      );

      expect(sorted.map((c) => c.id).toList(), ['ch3', 'ch2', 'ch1']);
    });

    test('filtrado por categoría mantiene el orden personalizado del usuario',
        () {
      final sports = [
        _makeChannel(id: 'tyc', name: 'TyC Sports', order: 1, category: 'Deportes'),
        _makeChannel(id: 'espn', name: 'ESPN', order: 2, category: 'Deportes'),
        _makeChannel(id: 'dsports', name: 'DSports', order: 5, category: 'Deportes'),
      ];

      final sorted = ChannelRankingService.sortChannels(
        sports,
        viewCounts: const {'dsports': 7, 'espn': 3},
        lastViewed: const {'dsports': 500, 'espn': 400},
      );

      expect(sorted.map((c) => c.id).toList(), ['dsports', 'espn', 'tyc']);
    });
  });

  group('ChannelRankingService.buildPersistedOrder', () {
    test('ordena por vistas DESC, lastViewed DESC, ignora <= 0 y respeta maxItems',
        () {
      final order = ChannelRankingService.buildPersistedOrder(
        viewCounts: const {
          'zero': 0,
          'neg': -1,
          'low': 1,
          'mid_old': 5,
          'mid_new': 5,
          'top': 12,
        },
        lastViewed: const {
          'mid_old': 1000,
          'mid_new': 2000,
          'top': 500,
          'low': 9000,
        },
        maxItems: 3,
      );

      expect(order, ['top', 'mid_new', 'mid_old']);
    });
  });
}
