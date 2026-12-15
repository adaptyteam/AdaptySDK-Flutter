import 'constants/argument.dart';
import 'models/adaptyui/adaptyui_localization_strategy.dart';

/// The localization arguments of the request that creates a flow view, the same for `AdaptyUI.createFlowView` and
/// for the creation parameters of `AdaptyUIFlowPlatformView`: [preferredLocales] as given, and [strategy] with
/// [resolverId], the id its custom resolver is registered under, when there is one.
Map<String, dynamic> flowViewLocalizationArguments({
  required List<String> preferredLocales,
  required AdaptyUILocalizationStrategy strategy,
  String? resolverId,
}) => {
  Argument.preferredLocales: preferredLocales,
  Argument.localizationStrategy: strategy.jsonValue(customId: resolverId),
};
