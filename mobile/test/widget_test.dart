import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:mastiplay_app/main.dart';
import 'package:mastiplay_app/state/app_state.dart';

void main() {
  testWidgets('MastiPlay renders stylish animated AuthScreen with Mobile, Gmail, and Facebook icons', (WidgetTester tester) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => AppState(),
        child: const MastiPlayApp(),
      ),
    );
    expect(find.text('MastiPlay'), findsOneWidget);
    expect(find.text('Quick Sign In'), findsOneWidget);
    expect(find.text('Mobile'), findsOneWidget);
    expect(find.text('Gmail'), findsOneWidget);
    expect(find.text('Facebook'), findsOneWidget);
  });
}
