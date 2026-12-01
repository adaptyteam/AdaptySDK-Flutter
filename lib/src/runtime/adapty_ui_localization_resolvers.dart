import 'package:flutter/foundation.dart' show visibleForTesting;

import '../models/adaptyui/adaptyui_localization_strategy.dart' show AdaptyUICustomLocalizationResolver;

/// The custom localization resolvers of the flow views this runtime creates, under the ids they go to the native
/// side with.
///
/// The native side asks a custom resolver only while a view is being created, so a resolver stays here from the
/// creation request until the view exists (an embedded view keeps its resolver while its widget lives). Every id
/// carries the token of the runtime, `flutter_<token>_<n>`: the request can reach every Flutter engine of the app and
/// every runtime, and the token keeps engines and runtimes from answering for each other.
final class AdaptyUILocalizationResolvers {
  /// Resolvers whose ids carry [token].
  AdaptyUILocalizationResolvers(String token)
    : assert(RegExp(r'^[0-9A-Za-z]+$').hasMatch(token), 'the token must be alphanumeric, it was "$token"'),
      _prefix = 'flutter_${token}_';

  final String _prefix;
  final _resolvers = <String, AdaptyUICustomLocalizationResolver>{};
  var _next = 0;

  /// Keeps [resolver] and returns its new id: the next `flutter_<token>_<n>` (`n` counting from 0) that holds no
  /// resolver, so an id taken by [debugRegisterAs] is skipped.
  String register(AdaptyUICustomLocalizationResolver resolver) {
    String id;
    do {
      id = '$_prefix${_next++}';
    } while (_resolvers.containsKey(id));
    _resolvers[id] = resolver;
    return id;
  }

  /// Forgets the resolver of [id]; an id that is not registered is ignored.
  void unregister(String id) => _resolvers.remove(id);

  /// The resolver registered under [id], null when there is none.
  AdaptyUICustomLocalizationResolver? resolverFor(String id) => _resolvers[id];

  /// Whether a request for [id] is this runtime's to answer: [id] is registered, or carries the token of this runtime
  /// (a resolver that was registered here and is gone).
  bool owns(String id) => _resolvers.containsKey(id) || id.startsWith(_prefix);

  /// Keeps [resolver] under [id], whatever its form.
  @visibleForTesting
  void debugRegisterAs(String id, AdaptyUICustomLocalizationResolver resolver) => _resolvers[id] = resolver;

  /// The number of resolvers registered.
  @visibleForTesting
  int get length => _resolvers.length;
}
