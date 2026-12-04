import 'package:adapty_flutter/src/models/adaptyui/adaptyui_localization_strategy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('built-in strategies encode their resolver', () {
    expect(AdaptyUILocalizationStrategy.auto.jsonValue(), {'resolver': 'auto'});
    expect(AdaptyUILocalizationStrategy.system.jsonValue(), {'resolver': 'system'});
    expect(AdaptyUILocalizationStrategy.legacy.jsonValue(), {'resolver': 'legacy'});
    expect(AdaptyUILocalizationStrategy.auto.customResolver, isNull);
    expect(AdaptyUILocalizationStrategy.system.customResolver, isNull);
    expect(AdaptyUILocalizationStrategy.legacy.customResolver, isNull);
  });

  test('a custom strategy encodes its fallback resolver and the id it is given', () {
    final strategy = AdaptyUILocalizationStrategy.custom(
      (preferred, source) => null,
      fallbackResolver: AdaptyUILocalizationResolver.legacy,
    );

    expect(strategy.jsonValue(customId: 'flutter_x_0'), {'resolver': 'legacy', 'custom_id': 'flutter_x_0'});
    expect(strategy.customResolver, isNotNull);

    final defaulted = AdaptyUILocalizationStrategy.custom((preferred, source) => null);
    expect(defaulted.jsonValue(customId: 'flutter_x_1'), {'resolver': 'auto', 'custom_id': 'flutter_x_1'});
  });

  test('a custom strategy without an id encodes only its resolver', () {
    final strategy = AdaptyUILocalizationStrategy.custom((preferred, source) => null);

    expect(strategy.jsonValue(), {'resolver': 'auto'});
  });

  test('toString names the strategy', () {
    expect(AdaptyUILocalizationStrategy.auto.toString(), 'AdaptyUILocalizationStrategy.auto');
    expect(AdaptyUILocalizationStrategy.system.toString(), 'AdaptyUILocalizationStrategy.system');
    expect(AdaptyUILocalizationStrategy.legacy.toString(), 'AdaptyUILocalizationStrategy.legacy');
    expect(
      AdaptyUILocalizationStrategy.custom(
        (preferred, source) => null,
        fallbackResolver: AdaptyUILocalizationResolver.legacy,
      ).toString(),
      'AdaptyUILocalizationStrategy.custom(fallbackResolver: legacy)',
    );
  });

  test('an app can build a source to test its resolver', () {
    final source = AdaptyUILocalizationSource(locales: ['en', 'fr'], defaultLocale: 'en');
    final withoutDefault = AdaptyUILocalizationSource(locales: ['en']);

    expect(source.locales, ['en', 'fr']);
    expect(source.defaultLocale, 'en');
    expect(withoutDefault.defaultLocale, isNull);
  });

  test('the source read from the native side is unmodifiable and may lack a default', () {
    final source = AdaptyUILocalizationSourceJSONBuilder.fromJsonValue({
      'locales': ['en', 'pt-BR'],
      'default_locale': 'en',
    });

    expect(source.locales, ['en', 'pt-BR']);
    expect(source.defaultLocale, 'en');
    expect(() => source.locales.add('de'), throwsUnsupportedError);

    final withoutDefault = AdaptyUILocalizationSourceJSONBuilder.fromJsonValue({
      'locales': ['en'],
    });
    expect(withoutDefault.defaultLocale, isNull);
  });

  test('a source prints its locales and default locale', () {
    expect(
      AdaptyUILocalizationSource(locales: ['en', 'de'], defaultLocale: 'en').toString(),
      '(locales: [en, de], defaultLocale: en)',
    );
  });

  test('a source without locales or with a non-string locale fails to read', () {
    expect(
      () => AdaptyUILocalizationSourceJSONBuilder.fromJsonValue({'default_locale': 'en'}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => AdaptyUILocalizationSourceJSONBuilder.fromJsonValue({'locales': 'en'}),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => AdaptyUILocalizationSourceJSONBuilder.fromJsonValue({
        'locales': ['en', 1],
      }),
      throwsA(isA<TypeError>()),
    );
    expect(
      () => AdaptyUILocalizationSourceJSONBuilder.fromJsonValue({
        'locales': ['en'],
        'default_locale': 1,
      }),
      throwsA(isA<TypeError>()),
    );
  });

  group('equality', () {
    String? first(List<String> preferred, AdaptyUILocalizationSource source) => null;
    String? second(List<String> preferred, AdaptyUILocalizationSource source) => null;

    test('built-in strategies are equal to themselves and different from each other', () {
      expect(AdaptyUILocalizationStrategy.auto, AdaptyUILocalizationStrategy.auto);
      expect(AdaptyUILocalizationStrategy.auto, isNot(AdaptyUILocalizationStrategy.system));
      expect(AdaptyUILocalizationStrategy.system, isNot(AdaptyUILocalizationStrategy.legacy));
    });

    test('custom strategies from the same resolver and fallback are equal, even when not const', () {
      final a = AdaptyUILocalizationStrategy.custom(first, fallbackResolver: AdaptyUILocalizationResolver.system);
      final b = AdaptyUILocalizationStrategy.custom(first, fallbackResolver: AdaptyUILocalizationResolver.system);

      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('custom strategies differ by resolver function or by fallback', () {
      final base = AdaptyUILocalizationStrategy.custom(first);

      expect(base, isNot(AdaptyUILocalizationStrategy.custom(second)));
      expect(
        base,
        isNot(AdaptyUILocalizationStrategy.custom(first, fallbackResolver: AdaptyUILocalizationResolver.legacy)),
      );
      expect(base, isNot(AdaptyUILocalizationStrategy.auto));
    });

    test('a source keeps its own unmodifiable copy of the list', () {
      final given = ['en', 'fr'];
      final source = AdaptyUILocalizationSource(locales: given, defaultLocale: 'en');
      final hash = source.hashCode;

      given.add('de');

      expect(source.locales, ['en', 'fr']);
      expect(source.hashCode, hash);
      expect(() => source.locales.add('de'), throwsUnsupportedError);
    });

    test('sources with the same lists and default locale are equal', () {
      final a = AdaptyUILocalizationSource(locales: ['en', 'fr'], defaultLocale: 'en');
      final b = AdaptyUILocalizationSource(locales: ['en', 'fr'], defaultLocale: 'en');

      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('sources differ by list content, list order or default locale', () {
      final base = AdaptyUILocalizationSource(locales: ['en', 'fr'], defaultLocale: 'en');

      expect(base, isNot(AdaptyUILocalizationSource(locales: ['en'], defaultLocale: 'en')));
      expect(base, isNot(AdaptyUILocalizationSource(locales: ['fr', 'en'], defaultLocale: 'en')));
      expect(base, isNot(AdaptyUILocalizationSource(locales: ['en', 'fr'])));
    });
  });

  test('the custom resolver is synchronous', () {
    final Object sync = (List<String> p, AdaptyUILocalizationSource s) => null;
    final Object async = (List<String> p, AdaptyUILocalizationSource s) async => 'en';

    expect(sync, isA<AdaptyUICustomLocalizationResolver>());
    expect(async, isNot(isA<AdaptyUICustomLocalizationResolver>()));
  });
}
