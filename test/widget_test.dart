import 'package:flutter_test/flutter_test.dart';
import 'package:ucu_nav/main.dart'; // Make sure this matches your project name

void main() {
  testWidgets('App loads smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const UcuNavApp());
  });
}
