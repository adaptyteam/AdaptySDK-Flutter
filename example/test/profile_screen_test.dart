import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_profile.dart' show AdaptyProfileJSONBuilder;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:adapty_recipes/app/app_controller.dart';
import 'package:adapty_recipes/app/user_manager.dart';
import 'package:adapty_recipes/ui/adaptive.dart';
import 'package:adapty_recipes/ui/profile_screen.dart';

void main() {
  late AppController controller;

  setUp(() {
    controller = AppController(userManager: UserManager())..isInitialized = true;
  });

  tearDown(() {
    controller.dispose();
  });

  testWidgets('terminal profile failure shows Unavailable without a spinner', (tester) async {
    controller.errorMessage = 'Profile: offline';

    await _pumpProfileScreen(tester, controller);

    final premiumRow = find.byWidgetPredicate(
      (widget) => widget is InfoRow && widget.title == 'Premium' && widget.subtitle == 'Unavailable',
    );
    expect(premiumRow, findsOneWidget);
    expect(find.descendant(of: premiumRow, matching: find.byType(CircularProgressIndicator)), findsNothing);
  });

  testWidgets('identity update without a profile shows Loading with a spinner', (tester) async {
    controller.isUpdatingIdentity = true;

    await _pumpProfileScreen(tester, controller);

    final premiumRow = find.byWidgetPredicate(
      (widget) => widget is InfoRow && widget.title == 'Premium' && widget.subtitle == 'Loading',
    );
    expect(premiumRow, findsOneWidget);
    expect(find.descendant(of: premiumRow, matching: find.byType(CircularProgressIndicator)), findsOneWidget);
  });

  testWidgets('purchase restore without a profile shows Loading with a spinner', (tester) async {
    controller.isRestoringPurchases = true;

    await _pumpProfileScreen(tester, controller);

    final premiumRow = find.byWidgetPredicate(
      (widget) => widget is InfoRow && widget.title == 'Premium' && widget.subtitle == 'Loading',
    );
    expect(premiumRow, findsOneWidget);
    expect(find.descendant(of: premiumRow, matching: find.byType(CircularProgressIndicator)), findsOneWidget);
  });

  testWidgets('the flow locale and strategy rows set what the next flow view is built with', (tester) async {
    await _pumpProfileScreen(tester, controller);
    await tester.scrollUntilVisible(find.text('Flow locales'), 200, scrollable: find.byType(Scrollable).first);

    expect(find.text('Localization strategy'), findsOneWidget);
    expect(controller.localizationStrategy, same(AdaptyUILocalizationStrategy.auto));

    await tester.tap(find.text('Flow locales'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom list'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), ' pt-BR , ,en ');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Custom list: pt-BR, en'), findsOneWidget);
    expect(controller.flowLocalesChoice, FlowLocalesChoice.custom(const ['pt-BR', 'en']));
    expect(controller.preferredLocales(deviceLanguages: const ['de'], appLanguage: 'fr'), ['pt-BR', 'en']);

    await tester.tap(find.text('Localization strategy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom resolver'));
    await tester.pumpAndSettle();

    expect(controller.strategyChoice, FlowStrategyChoice.customResolver);
    expect(
      controller.localizationStrategy,
      const AdaptyUILocalizationStrategy.custom(firstPreferredLanguageOfTheFlow),
    );
    expect(find.text('Custom resolver'), findsOneWidget);

    await tester.tap(find.text('Flow locales'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Flow default'));
    await tester.pumpAndSettle();

    expect(find.text('Flow default: []'), findsOneWidget);
    expect(controller.preferredLocales(deviceLanguages: const ['de'], appLanguage: 'fr'), isEmpty);
  });

  testWidgets('the profile shows its virtual currency balances by id', (tester) async {
    controller.profile = AdaptyProfileJSONBuilder.fromJsonValue({
      'profile_id': 'profile-1',
      'segment_hash': 'segment-hash',
      'timestamp': 1,
      'is_test_user': false,
      'virtual_currencies': {
        'gems': {'available': 3},
        'coins': {'available': 120},
      },
    });

    await _pumpProfileScreen(tester, controller);

    expect(
      find.byWidgetPredicate(
        (w) => w is InfoRow && w.title == 'Virtual Currencies' && w.subtitle == 'coins: 120, gems: 3',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a profile without balances says none are in the profile', (tester) async {
    controller.profile = AdaptyProfileJSONBuilder.fromJsonValue({
      'profile_id': 'profile-1',
      'segment_hash': 'segment-hash',
      'timestamp': 1,
      'is_test_user': false,
    });

    await _pumpProfileScreen(tester, controller);

    expect(
      find.byWidgetPredicate(
        (w) => w is InfoRow && w.title == 'Virtual Currencies' && w.subtitle == 'None in the profile',
      ),
      findsOneWidget,
    );
  });
}

Future<void> _pumpProfileScreen(WidgetTester tester, AppController controller) {
  return tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: ProfileScreen(controller: controller)),
    ),
  );
}
