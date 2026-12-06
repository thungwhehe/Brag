import 'package:bragapp/core/data/goong_service.dart';
import 'package:bragapp/core/models.dart';
import 'package:bragapp/features/driver/route_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('distance follows bends, changes instruction after turning and detects lateral deviation', () {
    const a = Place('', 21, 105),
        b = Place('', 21.001, 105),
        c = Place('', 21.001, 105.001);
    final progress = RouteProgress(
      GoongRoute(
        points: [a, b, c],
        distanceMeters: 215,
        durationSeconds: 60,
        turns: [const GoongTurn(b, 'Rẽ phải', 'right')],
      ),
    );
    final before = progress.match(const Place('', 21.0005, 105.00001));
    expect(before.offset, lessThan(2));
    expect(before.position.lng, 105);
    final remaining = progress.remainingPoints(before.along);
    expect(remaining.first.lat, closeTo(21.0005, 0.000001));
    expect(remaining.skip(1), [b, c]);
    expect(progress.remainingPoints(progress.cumulative.last), isEmpty);
    expect(progress.nextTurn(before.along)!.$1, closeTo(56, 2));
    final after = progress.match(
      const Place('', 21.001, 105.0004),
      previous: before.along,
    );
    expect(after.bearing, closeTo(90, 1));
    expect(progress.nextTurn(after.along), isNull);
    expect(
      progress.match(const Place('', 21.0005, 104.999)).offset,
      greaterThan(90),
    );
  });
}
