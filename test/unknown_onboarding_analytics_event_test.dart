// ignore_for_file: deprecated_member_use_from_same_package
/// An analytics event of an onboarding that this version of the SDK does not know reaches the app as an
/// [AdaptyOnboardingsAnalyticsEventUnknown] with its name, and the events after it keep coming.
import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:adapty_flutter/src/models/adapty_onboarding.dart' show AdaptyOnboardingJSONBuilder;
import 'package:adapty_flutter/src/runtime/adapty_platform_info.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_platform_views.dart';
import 'support/fake_transport.dart';
import 'support/test_platform_info.dart';
import 'support/test_runtime.dart';

const _uiKit = TestPlatformInfo(isIOS: false, isAndroid: false, viewKind: AdaptyPlatformViewKind.uiKit, logTag: 'i');
const _meta = {'onboarding_id': 'onboarding-id', 'screen_cid': 'screen-2', 'screen_index': 2, 'total_screens': 5};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('an unknown event name arrives as an unknown event with the name, and a known one still arrives', (
    tester,
  ) async {
    final transport = FakeTransport();
    installTestRuntime(transport: transport, platform: _uiKit);
    final views = FakePlatformViews.install(tester);
    final events = <AdaptyOnboardingsAnalyticsEvent>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: AdaptyUIOnboardingPlatformView(
          onboarding: _onboarding(),
          onAnalyticsEvent: (meta, event) => events.add(event),
        ),
      ),
    );
    final id = views.created.single.id;
    final view = {'id': 'flutter_native_$id', 'placement_id': 'placement-id', 'variation_id': 'variation-id'};

    await transport.deliver('onboarding_on_analytics_action', {
      'view': view,
      'meta': _meta,
      'event': {'name': 'onboarding_event_from_the_future'},
    });
    await transport.deliver('onboarding_on_analytics_action', {
      'view': view,
      'meta': _meta,
      'event': {'name': 'onboarding_started'},
    });

    expect(events, hasLength(2));
    expect(events[0], isA<AdaptyOnboardingsAnalyticsEventUnknown>());
    expect((events[0] as AdaptyOnboardingsAnalyticsEventUnknown).name, 'onboarding_event_from_the_future');
    expect(events[1], isA<AdaptyOnboardingsAnalyticsEventOnboardingStarted>());
    await tester.pumpWidget(const SizedBox());
  });
}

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
