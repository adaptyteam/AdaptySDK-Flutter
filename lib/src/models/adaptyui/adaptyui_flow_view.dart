import 'package:meta/meta.dart' show immutable;

import '../../adapty.dart';
import 'adaptyui_dialog.dart';
import 'adaptyui_ios_presentation_style.dart';
import '../private/json_builder.dart';

part '../private/adaptyui_flow_view_json_builder.dart';

@immutable
class AdaptyUIFlowView {
  /// The unique identifier of the view.
  final String id;

  /// The identifier of placement.
  final String placementId;

  /// The identifier of flow variation.
  final String variationId;

  /// The localization the view was actually built with.
  ///
  /// It is the localization of the flow that the `localizationStrategy` chose from the `preferredLocales` passed to
  /// [AdaptyUI.createFlowView] or [AdaptyUIFlowPlatformView], or, when it chose none, the flow's default localization
  /// (`en` when the flow has no default but has `en`).
  /// On iOS it is `null` in the view passed to the [AdaptyUISystemRequestsHandler] and
  /// [AdaptyUIObserverModeResolver] methods for a flow shown by [AdaptyUIFlowPlatformView], and in the view passed
  /// with the error of a flow that widget never showed.
  final String? locale;

  const AdaptyUIFlowView._(
    this.id,
    this.placementId,
    this.variationId,
    this.locale,
  );

  @override
  String toString() => '(id: $id, '
      'placementId: $placementId, '
      'variationId: $variationId, '
      'locale: $locale)';

  /// Presents this view. On iOS, [iosPresentationStyle] picks full screen, the default, or a page
  /// sheet the user can swipe down; Android ignores it.
  ///
  /// Works only with a view created by [AdaptyUI.createFlowView]. Fails with
  /// [AdaptyErrorCode.wrongParam] for a view shown by [AdaptyUIFlowPlatformView], once this view is
  /// released, while this view is presented, also with the in-app browser, a dialog shown with
  /// [showDialog] or another screen over it, or while another flow view is presented. On iOS, while
  /// the presented flow has such a screen over it, another flow is shown on top. iOS also invokes
  /// [AdaptyUIFlowsEventsObserver.flowViewDidDisappear] when the in-app browser opens over the flow,
  /// so presenting this view again from there fails.
  Future<void> present({
    AdaptyUIIOSPresentationStyle iosPresentationStyle = AdaptyUIIOSPresentationStyle.fullScreen,
  }) =>
      AdaptyUI().presentFlowView(this, iosPresentationStyle: iosPresentationStyle);

  /// Dismisses this view. Works only with a view created by [AdaptyUI.createFlowView]: for a view
  /// shown by [AdaptyUIFlowPlatformView], or once this view is released, it fails with
  /// [AdaptyErrorCode.wrongParam]. On iOS, the in-app browser, a dialog or another screen over this
  /// view closes with it.
  ///
  /// **Parameters**
  /// - [destroy]: with `true`, the default, the view is released: create a new one to show the
  /// flow again. With `false` it stays alive, and [present] resumes it where the user left it,
  /// until you release it with [destroy] or dismiss it with `destroy: true`. On Android, what its
  /// script sends while it is dismissed, such as a custom action, reaches your app only once it is
  /// presented again, and the flow can start over then, for example if your app has created 8
  /// or more other flow views since.
  Future<void> dismiss({bool destroy = true}) => AdaptyUI().dismissFlowView(this, destroy: destroy);

  /// Releases this view when you won't present it again: if it was never presented, or if [dismiss]
  /// kept it alive with `destroy: false`. After [dismiss] with `destroy: true` it is already
  /// released. A presented view is closed, on iOS without the animation and together with what is
  /// over it, and the call doesn't wait for it: to close it, use [dismiss] instead. On iOS, a page
  /// sheet the user swiped down also stays alive until released, but at that moment no event tells
  /// it apart from the in-app browser opening over the flow: both invoke only
  /// [AdaptyUIFlowsEventsObserver.flowViewDidDisappear]. Don't release it on that method alone.
  ///
  /// Works only with a view created by [AdaptyUI.createFlowView]: for a view shown by
  /// [AdaptyUIFlowPlatformView], or once this view is released, it fails with
  /// [AdaptyErrorCode.wrongParam].
  Future<void> destroy() => AdaptyUI().destroyFlowView(this);

  /// Sends [payload] to the script of this flow as the `applicationMsg` SDK event.
  ///
  /// Completes once the message is passed to the flow, not once the script has handled it. Await
  /// each call when the order matters. Fails with [AdaptyErrorCode.wrongParam] if `json.encode`
  /// can't encode [payload], or once [dismiss] or [destroy] has released this view. A view from
  /// [AdaptyUI.createFlowView] takes messages before it is presented too. What its script sends back
  /// before the first [present] is lost on iOS; on Android it reaches your app once the view is
  /// presented. Android can restart the script of a view that isn't on screen, for example if your
  /// app has created 8 or more other flow views since; what earlier messages changed in it is
  /// then lost. For a script that isn't running it keeps the last 16 messages.
  Future<void> sendAppMessage(Map<String, dynamic> payload) => AdaptyUI().sendAppMessage(this, payload);

  /// Call this function if you wish to present the dialog.
  ///
  /// On Android, show it only while the flow is on screen: a call while the app is in the
  /// background or while another screen, for example the in-app browser, covers the flow can
  /// crash the app.
  ///
  /// On iOS, if the view is dismissed or released while the dialog is open, the returned Future
  /// never completes.
  ///
  /// **Parameters**
  /// - [title]: The title of the dialog; leave it out for a dialog without a title.
  /// - [content]: The text of the dialog; leave it out for a dialog without text.
  /// - [primaryActionTitle]: The action title to display as part of the dialog. If you provide two actions, be sure
  /// [primaryActionTitle] cancels the operation and leaves things unchanged.
  /// - [secondaryActionTitle]: The secondary action title to display as part of the dialog.
  Future<AdaptyUIDialogActionType> showDialog({
    String? title,
    String? content,
    required String primaryActionTitle,
    String? secondaryActionTitle,
  }) =>
      AdaptyUI().showDialog(
        id,
        title: title,
        content: content,
        primaryActionTitle: primaryActionTitle,
        secondaryActionTitle: secondaryActionTitle,
      );
}
