import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:floorytime/models/geometry.dart';
import 'package:floorytime/state/canvas_state_provider.dart';

void main() {
  group('cursorMmProvider', () {
    test('starts as null', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(cursorMmProvider), isNull);
    });

    test('can be set to a Point2D', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(cursorMmProvider.notifier).state = const Point2D(300, 450);
      expect(container.read(cursorMmProvider), equals(const Point2D(300, 450)));
    });

    test('can be cleared back to null', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(cursorMmProvider.notifier).state = const Point2D(100, 200);
      container.read(cursorMmProvider.notifier).state = null;
      expect(container.read(cursorMmProvider), isNull);
    });

    test('each container has independent state', () {
      final c1 = ProviderContainer();
      final c2 = ProviderContainer();
      addTearDown(c1.dispose);
      addTearDown(c2.dispose);
      c1.read(cursorMmProvider.notifier).state = const Point2D(1, 2);
      expect(c2.read(cursorMmProvider), isNull);
    });
  });
}
