/// On a platform with no native SDK behind the plugin (web, macOS, Linux, Windows), the platform views draw nothing
/// and create no native view, and a call fails with an internal plugin error instead of crashing the app.
import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_flow.dart';
import 'package:adapty_flutter/src/models/adapty_onboarding.dart' show AdaptyOnboardingJSONBuilder;
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_platform_views.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _none = TestPlatformInfo(isIOS: false, isAndroid: false, viewKind: AdaptyPlatformViewKind.none, logTag: 'i');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the platform views of a platform without a native view', () {
    testWidgets('draw nothing for a flow and create no native view', (tester) async {
      installTestRuntime(platform: _none);
      final views = FakePlatformViews.install(tester);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: AdaptyUIFlowPlatformView(flow: _flow()),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(_shrunkBoxOf(tester, find.byType(AdaptyUIFlowPlatformView)), isTrue);
      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(AndroidView), findsNothing);
      expect(views.created, isEmpty);
    });

    testWidgets('draw nothing for an onboarding and create no native view', (tester) async {
      installTestRuntime(platform: _none);
      final views = FakePlatformViews.install(tester);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: AdaptyUIOnboardingPlatformView(onboarding: _onboarding()),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(_shrunkBoxOf(tester, find.byType(AdaptyUIOnboardingPlatformView)), isTrue);
      expect(find.byType(UiKitView), findsNothing);
      expect(find.byType(AndroidView), findsNothing);
      expect(views.created, isEmpty);
    });
  });

  group('a call on a platform where the plugin is not registered', () {
    // The adapty channel has no handler in the test, as on a platform without the plugin: the call throws
    // MissingPluginException.
    Matcher internalPluginErrorOf(String method) => isA<AdaptyError>()
        .having((e) => e.code, 'code', AdaptyErrorCode.internalPluginError)
        .having((e) => e.message, 'message', 'Internal plugin error in Adapty.$method()')
        .having((e) => e.detail, 'detail', contains('MissingPluginException'));

    test('fails with an internal plugin error that names the missing plugin', () async {
      await expectLater(Adapty().getProfile(), throwsA(internalPluginErrorOf('get_profile')));
    });

    test('fails the next call the same way, the SDK keeps working', () async {
      await expectLater(Adapty().getProfile(), throwsA(internalPluginErrorOf('get_profile')));
      await expectLater(Adapty().logout(), throwsA(internalPluginErrorOf('logout')));
    });
  });
}

/// Whether what [widget] builds is a `SizedBox.shrink`, a box of no width and no height.
bool _shrunkBoxOf(WidgetTester tester, Finder widget) {
  final box = tester.widget<SizedBox>(find.descendant(of: widget, matching: find.byType(SizedBox)));
  return box.width == 0 && box.height == 0 && box.child == null;
}

AdaptyFlow _flow() => AdaptyFlowJSONBuilder.fromJsonValue({
  'placement': {
    'developer_id': 'placement-id',
    'audience_name': 'Audience',
    'revision': 1,
    'ab_test_name': 'Experiment',
    'placement_audience_version_id': 'placement-audience-version-id',
  },
  'flow_id': 'flow-id',
  'flow_name': 'Flow',
  'variation_id': 'variation-id',
  'remote_configs': <dynamic>[],
  'variations': <dynamic>[],
  'ui_schema': {
    'layouts': [
      {'flow_layout_id': 'flow-layout-id'},
    ],
    'grids': <dynamic>[],
  },
  'response_created_at': 0,
});

AdaptyOnboarding _onboarding() => AdaptyOnboardingJSONBuilder.fromJsonValue({
  'placement': {
    'developer_id': 'placement-id',
    'audience_name': 'Audience',
    'revision': 1,
    'ab_test_name': 'Experiment',
    'placement_audience_version_id': 'placement-audience-version-id',
  },
  'onboarding_id': 'onboarding-id',
  'onboarding_name': 'Onboarding',
  'variation_id': 'variation-id',
  'response_created_at': 0,
  'onboarding_builder': {'config_url': 'https://example.com/config'},
  'request_locale': 'en',
});
