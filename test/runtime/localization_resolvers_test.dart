/// The custom localization resolvers a runtime keeps while its flow views are created: the ids they go to the native
/// side under, the ids the runtime answers for, and that a runtime keeps them apart from every other runtime.
import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/runtime/adapty_runtime.dart';
import 'package:adapty_flutter/src/runtime/adapty_ui_localization_resolvers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/test_runtime.dart';

final _source = AdaptyUILocalizationSource(locales: ['en', 'de'], defaultLocale: 'en');

String? _english(List<String> preferredLocales, AdaptyUILocalizationSource source) => 'en';

String? _german(List<String> preferredLocales, AdaptyUILocalizationSource source) => 'de';

void main() {
  test('ids carry the runtime token and count from zero', () {
    final resolvers = installTestRuntime(resolverToken: 'tok').ui.localizationResolvers;

    expect(resolvers.register(_english), 'flutter_tok_0');
    expect(resolvers.register(_german), 'flutter_tok_1');
  });

  test('register skips an id a test registered by hand', () {
    final resolvers = installTestRuntime(resolverToken: 'tok').ui.localizationResolvers;
    resolvers.debugRegisterAs('flutter_tok_0', _english);

    expect(resolvers.register(_german), 'flutter_tok_1');
    expect(resolvers.resolverFor('flutter_tok_0'), same(_english));
    expect(resolvers.resolverFor('flutter_tok_1'), same(_german));
  });

  test('the default token is eight characters of 0-9A-Za-z', () {
    final runtime = installTestRuntime();
    final token = runtime.environment.resolverToken;

    expect(token, matches(RegExp(r'^[0-9A-Za-z]{8}$')));
    expect(runtime.ui.localizationResolvers.register(_english), 'flutter_${token}_0');
  });

  test('a resolver is found until it is unregistered', () {
    final resolvers = installTestRuntime(resolverToken: 'tok').ui.localizationResolvers;

    final id = resolvers.register(_english);
    expect(resolvers.resolverFor(id), same(_english));
    expect(resolvers.length, 1);

    resolvers.unregister(id);
    expect(resolvers.resolverFor(id), isNull);
    expect(resolvers.length, 0);
  });

  test('unregister of an unknown id does nothing', () {
    final resolvers = installTestRuntime(resolverToken: 'tok').ui.localizationResolvers;
    final id = resolvers.register(_english);

    resolvers.unregister('flutter_tok_9');
    resolvers.unregister('flutter_other_0');

    expect(resolvers.length, 1);
    expect(resolvers.resolverFor(id), same(_english));
  });

  test('two resolvers registered at once stay apart', () async {
    final resolvers = installTestRuntime(resolverToken: 'tok').ui.localizationResolvers;

    final english = resolvers.register(_english);
    final german = resolvers.register(_german);

    expect(english, isNot(german));
    expect(resolvers.length, 2);
    expect(await resolvers.resolverFor(english)!(['fr'], _source), 'en');
    expect(await resolvers.resolverFor(german)!(['fr'], _source), 'de');

    resolvers.unregister(english);
    expect(resolvers.resolverFor(english), isNull);
    expect(await resolvers.resolverFor(german)!(['fr'], _source), 'de');
  });

  test('a runtime owns its token and the ids registered with it, not another token', () {
    final resolvers = installTestRuntime(resolverToken: 'tok').ui.localizationResolvers;

    expect(resolvers.owns('flutter_tok_9'), isTrue, reason: 'its own token, registered or not');
    expect(resolvers.owns('flutter_other_0'), isFalse);
    expect(resolvers.owns('flutter_tok'), isFalse);
    expect(resolvers.owns('flutter_tok2_0'), isFalse, reason: 'the token ends at the underscore');
    expect(resolvers.owns('resolver_x'), isFalse);
    expect(resolvers.owns('xflutter_tok_0'), isFalse, reason: 'the prefix is at the start');
    expect(resolvers.owns('Flutter_tok_0'), isFalse, reason: 'the prefix is case sensitive');

    resolvers.debugRegisterAs('resolver_x', _german);
    expect(resolvers.owns('resolver_x'), isTrue);
    expect(resolvers.resolverFor('resolver_x'), same(_german));
    expect(resolvers.length, 1);

    resolvers.unregister('resolver_x');
    expect(resolvers.owns('resolver_x'), isFalse);
  });

  test('a token that is not alphanumeric is refused', () {
    expect(() => AdaptyUILocalizationResolvers('a_b'), throwsAssertionError);
    expect(() => AdaptyUILocalizationResolvers(''), throwsAssertionError);
    expect(() => AdaptyUILocalizationResolvers('tok'), returnsNormally);
  });

  test('each runtime has its own registry', () {
    final first = installTestRuntime(resolverToken: 'first');
    final second = AdaptyRuntime(transport: FakeTransport(), resolverToken: 'second');
    addTearDown(second.debugDispose);

    final id = first.ui.localizationResolvers.register(_english);

    expect(second.ui.localizationResolvers.length, 0);
    expect(second.ui.localizationResolvers.resolverFor(id), isNull);
    expect(second.ui.localizationResolvers.owns(id), isFalse);
    expect(second.ui.localizationResolvers.register(_german), 'flutter_second_0');
    expect(first.ui.localizationResolvers.owns('flutter_second_0'), isFalse);
    expect(first.ui.localizationResolvers.length, 1);
  });

  test('two runtimes without a token get different ones', () {
    final first = installTestRuntime();
    final second = AdaptyRuntime(transport: FakeTransport());
    addTearDown(second.debugDispose);

    expect(first.environment.resolverToken, isNot(second.environment.resolverToken));
  });
}
