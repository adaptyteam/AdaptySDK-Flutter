import 'package:flutter/foundation.dart' show listEquals;
import 'package:meta/meta.dart' show immutable;

import '../private/json_builder.dart';

part '../private/adaptyui_localization_strategy_json_builder.dart';

/// How a flow chooses the localization to show from `preferredLocales`.
///
/// `preferredLocales` is the list of locales to show the flow in, most preferred first. The flow has its own list of
/// localizations; the strategy matches the one to the other.
@immutable
final class AdaptyUILocalizationStrategy {
  /// Uses [AdaptyUILocalizationResolver.legacy] for flows made in the legacy Paywall Builder and
  /// [AdaptyUILocalizationResolver.system] for all other flows. This is the default.
  static const auto = AdaptyUILocalizationStrategy._(AdaptyUILocalizationResolver.auto, null);

  /// Matches the whole list of preferred locales the way the platform matches the localizations of an app, so that,
  /// for example, `pt-BR` finds the localization `pt`.
  static const system = AdaptyUILocalizationStrategy._(AdaptyUILocalizationResolver.system, null);

  /// Looks only at the first preferred locale and drops its trailing subtags, so that, for example, `en-GB` finds
  /// the localization `en`.
  ///
  /// The locale is lowercased first, with `_` turned into `-` (so `en_GB` also finds `en`), and compared with the
  /// localization ids exactly as written, so an id with upper-case letters, such as `pt-BR`, is not found; use
  /// [system] for such flows.
  static const legacy = AdaptyUILocalizationStrategy._(AdaptyUILocalizationResolver.legacy, null);

  /// Lets your code choose the localization.
  ///
  /// [resolver] receives the preferred locales and the [AdaptyUILocalizationSource] of the flow, and returns the id of
  /// one of `source.locales` or `source.defaultLocale`, spelled exactly as there, or `null` to leave the choice to
  /// [fallbackResolver]. An exception counts as `null`, and so does any other id.
  ///
  /// The resolver is asked while the flow view is being created, and only when the flow has more than one
  /// localization. It is synchronous and runs on the app's UI thread, blocking it while it runs, so keep it quick and
  /// do no I/O there. It also delays the first display of the flow. If it takes too long, the native side stops
  /// waiting after a short timeout, ignores the answer, and [fallbackResolver] chooses.
  /// For a flow whose localizations come with it, as in a flow made in the Flow Builder, the resolver is asked
  /// before the flow is loaded, so it may be asked even when creating the view then fails. A flow made in the
  /// legacy Paywall Builder is asked after it is loaded.
  ///
  /// With more than one Flutter engine on Android, do not attach a new engine while a flow view is being created: the
  /// request then falls back, and [fallbackResolver] chooses.
  const AdaptyUILocalizationStrategy.custom(
    AdaptyUICustomLocalizationResolver resolver, {
    AdaptyUILocalizationResolver fallbackResolver = AdaptyUILocalizationResolver.auto,
  }) : _resolver = fallbackResolver,
       _customResolver = resolver;

  const AdaptyUILocalizationStrategy._(this._resolver, this._customResolver);

  final AdaptyUILocalizationResolver _resolver;
  final AdaptyUICustomLocalizationResolver? _customResolver;

  /// Two strategies are equal when they use the same resolver (the built-in one, or the fallback of a custom strategy)
  /// and the same custom resolver function.
  ///
  /// Resolver functions are compared with `==`: the same top-level or static function, or the same method of the same
  /// object, is equal; two function literals are not, even with the same body.
  @override
  bool operator ==(Object other) =>
      other is AdaptyUILocalizationStrategy && other._resolver == _resolver && other._customResolver == _customResolver;

  @override
  int get hashCode => Object.hash(_resolver, _customResolver);

  @override
  String toString() => _customResolver == null
      ? 'AdaptyUILocalizationStrategy.${_resolver.name}'
      : 'AdaptyUILocalizationStrategy.custom(fallbackResolver: ${_resolver.name})';
}

/// A built-in way to match the preferred locales to the localizations of a flow.
enum AdaptyUILocalizationResolver {
  /// [legacy] for flows made in the legacy Paywall Builder, [system] otherwise.
  auto,

  /// Matches the whole list of preferred locales the way the platform matches app localizations (`pt-BR` finds `pt`).
  system,

  /// Looks only at the first preferred locale and drops its trailing subtags (`en-GB` finds `en`).
  ///
  /// The locale is lowercased first, with `_` turned into `-` (so `en_GB` also finds `en`), and compared with the
  /// localization ids exactly as written, so an id with upper-case letters, such as `pt-BR`, is not found; use
  /// [system] for such flows.
  legacy,
}

/// The localizations a flow offers, as given to an [AdaptyUICustomLocalizationResolver].
@immutable
final class AdaptyUILocalizationSource {
  /// Creates a source, for example to test a custom resolver. It keeps its own unmodifiable copy of [locales].
  AdaptyUILocalizationSource({required List<String> locales, this.defaultLocale})
    : locales = List.unmodifiable(locales);

  /// The ids of the localizations of the flow. The order is not specified.
  final List<String> locales;

  /// The id of the default localization of the flow; `null` when the flow has none.
  final String? defaultLocale;

  /// Two sources are equal when their lists have the same ids in the same order and the default locales are equal.
  @override
  bool operator ==(Object other) =>
      other is AdaptyUILocalizationSource && listEquals(other.locales, locales) && other.defaultLocale == defaultLocale;

  @override
  int get hashCode => Object.hash(Object.hashAll(locales), defaultLocale);

  @override
  String toString() => '(locales: $locales, defaultLocale: $defaultLocale)';
}

/// Chooses the localization of a flow.
///
/// Returns one of `source.locales` or `source.defaultLocale`, spelled exactly as there, or `null` to leave the choice
/// to the fallback resolver of the strategy. It is asked only when the flow has more than one localization. It is
/// synchronous and runs on the app's UI thread, so keep it quick (see [AdaptyUILocalizationStrategy.custom]). An
/// exception counts as `null`, and so does any other id.
///
/// `preferredLocales` are the ones passed to the flow view, trimmed and without blank entries, in an unmodifiable list
/// (a resolver that sorts it throws, which counts as `null`). The list may be empty: unlike a built-in strategy, which
/// then shows the default localization, a custom resolver is still asked when the flow has a choice.
typedef AdaptyUICustomLocalizationResolver =
    String? Function(List<String> preferredLocales, AdaptyUILocalizationSource source);
