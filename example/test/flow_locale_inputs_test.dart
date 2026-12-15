import 'package:adapty_recipes/ui/adaptive.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the device languages and the app language are written as language tags', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('pt', 'BR'), Locale('en')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    late ({List<String> deviceLanguages, String appLanguage}) inputs;

    await tester.pumpWidget(
      Localizations(
        locale: const Locale('fr', 'FR'),
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: Builder(
          builder: (context) {
            inputs = flowLocaleInputs(context);
            return const SizedBox();
          },
        ),
      ),
    );

    expect(inputs.deviceLanguages, ['pt-BR', 'en']);
    expect(inputs.appLanguage, 'fr-FR');
  });
}
