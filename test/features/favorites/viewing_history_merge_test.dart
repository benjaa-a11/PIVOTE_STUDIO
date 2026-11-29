import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pivote/features/favorites/data/services/viewing_history_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  tearDown(() async {
    await ViewingHistoryService.clearLocalCache(uid: 'user_a');
    await ViewingHistoryService.clearLocalCache(uid: 'user_b');
    await ViewingHistoryService.clearLocalCache(uid: 'user_legacy');
  });

  group('ViewingHistoryService.mergeSnapshots', () {
    test('toma máximos en viewCounts/lastViewed, mínimos positivos en firstViewed y ordena',
        () {
      const local = ViewingHistorySnapshot(
        viewCounts: {'ch1': 3, 'ch2': 1},
        lastViewed: {'ch1': 200, 'ch2': 150},
        firstViewed: {'ch1': 100, 'ch2': 150},
        channelOrder: ['ch1', 'ch2'],
        updatedAtMs: 200,
      );
      const remote = ViewingHistorySnapshot(
        viewCounts: {'ch1': 2, 'ch2': 5, 'ch3': 4},
        lastViewed: {'ch1': 300, 'ch2': 400, 'ch3': 250},
        firstViewed: {'ch1': 80, 'ch3': 250},
        channelOrder: ['ch2', 'ch3', 'ch1'],
        updatedAtMs: 400,
      );

      final merged = ViewingHistoryService.mergeSnapshots(
        local: local,
        remote: remote,
      );

      expect(merged.viewCounts, {'ch1': 3, 'ch2': 5, 'ch3': 4});
      expect(merged.lastViewed, {'ch1': 300, 'ch2': 400, 'ch3': 250});
      expect(merged.firstViewed, {'ch1': 80, 'ch2': 150, 'ch3': 250});
      expect(merged.channelOrder, ['ch2', 'ch3', 'ch1']);
      expect(merged.updatedAtMs, 400);
    });

    test('respeta tombstone remoto cuando el historial se vació más recientemente',
        () {
      const local = ViewingHistorySnapshot(
        viewCounts: {'ch1': 10},
        lastViewed: {'ch1': 500},
        firstViewed: {'ch1': 100},
        channelOrder: ['ch1'],
        updatedAtMs: 500,
      );
      const remote = ViewingHistorySnapshot(
        viewCounts: {},
        lastViewed: {},
        firstViewed: {},
        channelOrder: [],
        updatedAtMs: 900,
        clearedAtMs: 900,
      );

      final merged = ViewingHistoryService.mergeSnapshots(
        local: local,
        remote: remote,
      );

      expect(merged.viewCounts, isEmpty);
      expect(merged.channelOrder, isEmpty);
      expect(merged.clearedAtMs, 900);
    });

    test('respeta tombstone local frente a datos remotos más antiguos', () {
      const local = ViewingHistorySnapshot(
        viewCounts: {},
        lastViewed: {},
        firstViewed: {},
        channelOrder: [],
        updatedAtMs: 1200,
        clearedAtMs: 1200,
      );
      const remote = ViewingHistorySnapshot(
        viewCounts: {'ch1': 4},
        lastViewed: {'ch1': 800},
        firstViewed: {'ch1': 400},
        channelOrder: ['ch1'],
        updatedAtMs: 800,
      );

      final merged = ViewingHistoryService.mergeSnapshots(
        local: local,
        remote: remote,
      );

      expect(merged.viewCounts, isEmpty);
      expect(merged.channelOrder, isEmpty);
      expect(merged.clearedAtMs, 1200);
    });

    test('es compatible con documentos remotos legados sin updatedAtMs ni channelOrder',
        () {
      const local = ViewingHistorySnapshot.empty;
      const remote = ViewingHistorySnapshot(
        viewCounts: {'espn': 6, 'tyc': 2},
        lastViewed: {'espn': 200, 'tyc': 100},
        firstViewed: {'espn': 50, 'tyc': 50},
      );

      final merged = ViewingHistoryService.mergeSnapshots(
        local: local,
        remote: remote,
      );

      expect(merged.viewCounts, {'espn': 6, 'tyc': 2});
      expect(merged.channelOrder, ['espn', 'tyc']);
    });
  });

  group('ViewingHistoryService aislamiento por uid y migración', () {
    test('aísla historial y orden entre user_a y user_b', () async {
      SharedPreferences.setMockInitialValues({});

      await ViewingHistoryService.loadLocalForUser('user_a');
      await ViewingHistoryService.trackChannelView('canal_a1', uid: 'user_a');
      await ViewingHistoryService.trackChannelView('canal_a1', uid: 'user_a');
      await ViewingHistoryService.trackChannelView('canal_a2', uid: 'user_a');

      expect(
        await ViewingHistoryService.getPersistedChannelOrder(uid: 'user_a'),
        ['canal_a1', 'canal_a2'],
      );

      await ViewingHistoryService.clearLocalCache(uid: 'user_a');
      await ViewingHistoryService.loadLocalForUser('user_b');
      expect(
        await ViewingHistoryService.getAllViewCounts(uid: 'user_b'),
        isEmpty,
      );

      await ViewingHistoryService.trackChannelView('canal_b1', uid: 'user_b');
      expect(
        await ViewingHistoryService.getPersistedChannelOrder(uid: 'user_b'),
        ['canal_b1'],
      );
    });

    test('migra claves legadas una sola vez hacia el usuario activo y las limpia',
        () async {
      SharedPreferences.setMockInitialValues({
        'channel_view_counts': json.encode({'legacy_ch': 5}),
        'channel_last_viewed': json.encode({'legacy_ch': 12345}),
        'channel_first_viewed': json.encode({'legacy_ch': 10000}),
      });

      await ViewingHistoryService.loadLocalForUser('user_legacy');
      expect(
        await ViewingHistoryService.getAllViewCounts(uid: 'user_legacy'),
        {'legacy_ch': 5},
      );
      expect(
        await ViewingHistoryService.getPersistedChannelOrder(uid: 'user_legacy'),
        ['legacy_ch'],
      );

      final sp = await SharedPreferences.getInstance();
      expect(sp.containsKey('channel_view_counts'), isFalse);

      // Otra cuenta nueva no hereda datos de la cuenta migrada
      await ViewingHistoryService.loadLocalForUser('user_b');
      expect(
        await ViewingHistoryService.getAllViewCounts(uid: 'user_b'),
        isEmpty,
      );
    });
  });
}
