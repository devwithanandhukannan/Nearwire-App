import 'package:flutter_test/flutter_test.dart';
import 'package:nearwire/main.dart';

void main() {
  test('sizes are readable', () {
    expect(size(512), '1 KB');
    expect(size(5 << 20), '5.0 MB');
    expect(size(3 << 30), '3.00 GB');
  });
}
