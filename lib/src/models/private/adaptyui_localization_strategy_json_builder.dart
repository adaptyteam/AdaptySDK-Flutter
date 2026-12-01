part of '../adaptyui/adaptyui_localization_strategy.dart';

extension AdaptyUILocalizationStrategyJSONBuilder on AdaptyUILocalizationStrategy {
  Map<String, dynamic> jsonValue({String? customId}) => {
    _Keys.resolver: _resolver.name,
    if (customId != null) _Keys.customId: customId,
  };

  AdaptyUICustomLocalizationResolver? get customResolver => _customResolver;
}

extension AdaptyUILocalizationSourceJSONBuilder on AdaptyUILocalizationSource {
  static AdaptyUILocalizationSource fromJsonValue(Map<String, dynamic> json) {
    final locales = json[_Keys.locales];
    if (locales is! List) {
      throw FormatException('"${_Keys.locales}" of a localization source is not a list', locales);
    }

    return AdaptyUILocalizationSource(
      locales: List.unmodifiable(locales.map((e) => e as String)),
      defaultLocale: json.stringIfPresent(_Keys.defaultLocale),
    );
  }
}

class _Keys {
  static const resolver = 'resolver';
  static const customId = 'custom_id';
  static const locales = 'locales';
  static const defaultLocale = 'default_locale';
}
