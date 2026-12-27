import 'package:bragapp/core/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a named place shows its name, not its address', () {
    const place = Place(
      'Đại học Bách khoa Hà Nội, 1 Đại Cồ Việt, Hai Bà Trưng, Hà Nội',
      21.0049,
      105.8431,
      name: 'Đại học Bách khoa Hà Nội',
    );
    expect(place.shortLabel, 'Đại học Bách khoa Hà Nội');
  });

  test('an address shows only its first part', () {
    const place = Place(
      'Phố Huế, Hàng Bài, Hoàn Kiếm, Hà Nội',
      21.0189,
      105.8519,
    );
    expect(place.shortLabel, 'Phố Huế');
  });

  test('a house number keeps its street', () {
    const pin = Place(
      'Gần 12, Phố Huế, Hàng Bài, Hoàn Kiếm, Hà Nội',
      21.0189,
      105.8519,
      name: Place.pinnedName,
    );
    expect(pin.shortLabel, 'Gần 12 Phố Huế');
    const numbered = Place('15A, Tràng Tiền, Hoàn Kiếm', 21.02, 105.85);
    expect(numbered.shortLabel, '15A Tràng Tiền');
  });

  test('a short label keeps the landmark and the full label is unchanged', () {
    const place = Place(
      'Phố Huế, Hàng Bài, Hoàn Kiếm, Hà Nội',
      21.0189,
      105.8519,
      landmark: 'Cổng số 2',
    );
    expect(place.shortMeetingLabel, 'Phố Huế · Cổng số 2');
    expect(
      place.meetingLabel,
      'Phố Huế, Hàng Bài, Hoàn Kiếm, Hà Nội · Cổng số 2',
    );
  });
}
