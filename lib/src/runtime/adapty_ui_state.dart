import '../adaptyui_events_proxy.dart';
import '../adaptyui_observer_mode_resolver.dart';
import '../adaptyui_system_requests_handler.dart';
import 'adapty_diagnostics.dart';
import 'adapty_ui_localization_resolvers.dart';

/// What `AdaptyUI()` keeps between calls: the observers of flow and onboarding events with the embedded view errors
/// nobody listened for yet, the system requests handler, the observer mode resolver and the custom localization
/// resolvers of the flow views being created.
final class AdaptyUIState {
  /// The ids of the custom localization resolvers carry [resolverToken].
  AdaptyUIState(AdaptyDiagnostics diagnostics, {required String resolverToken})
    : eventsProxy = AdaptyUIEventsProxy(diagnostics),
      localizationResolvers = AdaptyUILocalizationResolvers(resolverToken);

  final AdaptyUIEventsProxy eventsProxy;

  /// The custom localization resolvers, by the id the native side asks them under.
  final AdaptyUILocalizationResolvers localizationResolvers;

  AdaptyUISystemRequestsHandler? systemRequestsHandler;

  AdaptyUIObserverModeResolver? observerModeResolver;
}
