import 'package:flutter_test/flutter_test.dart';

import 'package:cannes/app_settings.dart';
import 'package:cannes/main.dart';

void main() {
  testWidgets('shows welcome screen when not configured', (tester) async {
    final empty = AppSettings(
      region: '',
      bucket: '',
      accessKey: '',
      secretKey: '',
    );
    await tester.pumpWidget(CannesApp(initialSettings: empty));
    expect(find.text('Configure S3'), findsOneWidget);
  });
}
