import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'dart:convert' show json;

import '../adapty.dart';
import '../adaptyui_flow_localization.dart';
import '../adaptyui_events_proxy.dart' show AdaptyEmbeddedFlowActions, adaptyEmbeddedViewIdPrefix;
import '../adaptyui_observer.dart';
import '../constants/argument.dart';
import '../runtime/adapty_platform_info.dart';
import '../runtime/adapty_runtime.dart';
import '../models/private/json_builder.dart';
import '../models/adapty_error.dart';
import '../models/adapty_flow.dart';
import '../models/adapty_paywall_product.dart';
import '../models/adapty_product_identifier.dart';
import '../models/adapty_profile.dart';
import '../models/adapty_purchase_parameters.dart';
import '../models/adapty_purchase_result.dart';
import '../models/adaptyui/adaptyui_action.dart';
import '../models/adaptyui/adaptyui_flow_view.dart';
import '../models/adaptyui/adaptyui_localization_strategy.dart';
import '../models/custom_assets/adaptyui_custom_assets.dart';

/// Shows a flow inside your widget tree.
///
/// Flows require iOS 16 or later. When the flow can't be shown, the widget stays empty and reports
/// the error to [onDidReceiveError] and to the observer set with [AdaptyUI.setFlowsEventsObserver]:
/// show your own content instead. A widget removed while its flow is loading reports nothing, neither
/// an appear nor an error.
///
/// On Android, show the widget in an activity that extends `FlutterFragmentActivity`. In an
/// activity that can't host the flow, such as the plain `FlutterActivity` of the Flutter template,
/// the widget stays empty and reports [AdaptyErrorCode.platformNotSupported]. The widget uses the
/// activity its engine has when the widget is created.
///
/// On Android, the native view decides whether a press of the system Back button goes to the flow
/// or to the app's [Navigator]. While the flow is shown, it can take the presses, even when a route
/// covers its page, and run its own Back action or send [AndroidSystemBackAction]. After the app
/// returns from the background, the presses can go to the [Navigator] instead.
///
/// Custom elements are drawn as described in [AdaptyUI.createFlowView].
class AdaptyUIFlowPlatformView extends StatefulWidget {
  final AdaptyFlow flow;

  /// The locales to show the flow in, most preferred first, such as `['pt-BR', 'en']`.
  ///
  /// [localizationStrategy] matches them to the localizations of the flow. With `[]` a built-in strategy shows the
  /// flow in its default localization. To follow the languages of the device, pass
  /// `WidgetsBinding.instance.platformDispatcher.locales.map((l) => l.toLanguageTag()).toList()`; to follow the
  /// language of your app, `[Localizations.localeOf(context).toLanguageTag()]`; to show English when the flow has it,
  /// `['en']`. Strings missing from the chosen localization are filled in from the default one.
  ///
  /// Like every other creation parameter of this widget, it is read once when the native view is created. Changing
  /// it on a mounted widget has no effect — rebuild the widget under a different [Key] to show another localization.
  final List<String> preferredLocales;

  /// How [preferredLocales] are matched to the localizations of the flow; [AdaptyUILocalizationStrategy.auto] by
  /// default.
  ///
  /// Whether the strategy is custom is read once, when the native view is created: a widget created with a built-in
  /// strategy ignores a custom strategy given later. A widget created with a custom strategy answers the native side
  /// with the resolver of the strategy it was last built with; while that strategy is a built-in one, it leaves the
  /// choice to the fallback resolver of the strategy it was created with.
  final AdaptyUILocalizationStrategy localizationStrategy;

  /// The custom ID of a grid configured for this flow in the Adapty Flow
  /// Builder, to render instead of the grid selected automatically for the
  /// current device.
  ///
  /// Pass `null` to keep the automatic selection. The ID is matched exactly as
  /// given. An unknown ID leaves the widget empty, and the widget then calls [onDidReceiveError]
  /// with [AdaptyErrorCode.wrongParam].
  ///
  /// Like every other creation parameter of this widget, it is read once when
  /// the native view is created. Changing it on a mounted widget has no effect
  /// — rebuild the widget under a different [Key] to render another grid.
  final String? customLayoutId;

  /// How long the SDK waits for the view configuration of the flow before it loads it another way, 5 seconds by
  /// default; less than 1 second counts as 1. It isn't a limit on the whole load: after that time the flow can still
  /// appear. Except for test users, a configuration the SDK already has on the device, saved from an earlier load or
  /// found in the fallback file, is used without waiting.
  ///
  /// Like every other creation parameter of this widget, it is read once when the native view is created. Changing
  /// it on a mounted widget has no effect — rebuild the widget under a different [Key] to use another value.
  final Duration? loadTimeout;

  /// Android only. If `true`, the flow appears only after its products have loaded or failed to load, so prices show
  /// as soon as it does. A failure doesn't keep the flow from appearing. On iOS the products load while the flow does,
  /// and the flow appears without waiting for them. [loadTimeout] doesn't cover this wait. Defaults to `false`.
  ///
  /// Like every other creation parameter of this widget, it is read once when the native view is created. Changing
  /// it on a mounted widget has no effect — rebuild the widget under a different [Key] to use another value.
  final bool preloadProducts;

  /// Android only. If `true`, the flow view applies the safe-area insets as
  /// paddings. Has no effect on iOS. Defaults to `false` for the embedded view,
  /// which is usually hosted inside a widget tree that already manages
  /// safe-area insets (e.g. a `SafeArea`), so native paddings would double up.
  final bool androidEnableSafeArea;

  /// The text for each custom tag of the flow, by tag name. A tag whose name starts with `VC_` shows the balance
  /// of a virtual currency of the user, and the text you pass for it is not used.
  final Map<String, String>? customTags;
  final Map<String, DateTime>? customTimers;

  /// The asset for each custom asset of the flow, by asset id. On iOS, a Flutter asset that isn't
  /// found leaves the widget empty and reports [AdaptyErrorCode.wrongParam] to [onDidReceiveError].
  final Map<String, AdaptyCustomAsset>? customAssets;

  /// Data for the script of the flow, which reads it from `SDKEnv.startPayload` when the flow starts. It holds JSON
  /// values: `null`, `bool`, finite numbers, `String`, and lists and maps with `String` keys of these. A payload that
  /// can't be encoded fails the build of this widget, and a rebuild with such a payload replaces the view with an error
  /// widget; a later rebuild with a payload that can be encoded creates a new view, which starts the flow again.
  ///
  /// Like every other creation parameter of this widget, it is read once when the native view is created. Changing it
  /// to another payload that can be encoded has no effect on a mounted widget; rebuild the widget under a different
  /// [Key] to pass another payload.
  final Map<String, dynamic>? startPayload;

  final Map<AdaptyProductIdentifier, AdaptyPurchaseParameters>? productPurchaseParams;

  /// Called when the flow has loaded into the widget, whether or not the widget is on screen at that moment. On iOS it
  /// is called once for each native view the widget creates (see [startPayload]). On Android it is called again each
  /// time the widget's native view is detached from the window and attached again while the widget stays, for example
  /// when the app's Flutter view is recreated in the same activity; [onDidDisappear] is called before that.
  final void Function(AdaptyUIFlowView)? onDidAppear;

  /// Not called when the widget is removed, so do not rely on it for that. On iOS a flow shown by
  /// this widget does not report a disappear. On Android the disappear of a removed widget arrives
  /// after the widget has been disposed, so only the observer set with
  /// [AdaptyUI.setFlowsEventsObserver] receives it, as
  /// [AdaptyUIFlowsEventsObserver.flowViewDidDisappear]. While the widget stays, it is called on
  /// Android when the widget's native view is detached from the window, for example when the app's
  /// Flutter view is recreated in the same activity, and [onDidAppear] follows when the view is
  /// attached again.
  final void Function(AdaptyUIFlowView)? onDidDisappear;

  /// Called for every action of the flow. When it is set, the SDK's default handling is not used
  /// for this flow: the observer set with [AdaptyUI.setFlowsEventsObserver], if any, gets the
  /// actions as well and, if it keeps the default `flowViewDidPerformAction`, opens the URL of an
  /// [OpenUrlAction]; without such an observer nothing opens it — open it yourself, for example
  /// with `AdaptyUI().openUrl(url, openIn: openIn)`. When it is not set, the actions go to that
  /// observer, or, with none, to the default handling, which opens the URL of an [OpenUrlAction].
  /// Either way the flow is closed by removing the widget: [CloseAction] does not remove it.
  final void Function(AdaptyUIFlowView, AdaptyUIAction)? onDidPerformAction;
  final void Function(AdaptyUIFlowView, String)? onDidSelectProduct;
  final void Function(AdaptyUIFlowView, AdaptyPaywallProduct)? onDidStartPurchase;
  final void Function(AdaptyUIFlowView, AdaptyPaywallProduct, AdaptyPurchaseResult)? onDidFinishPurchase;
  final void Function(AdaptyUIFlowView, AdaptyPaywallProduct, AdaptyError)? onDidFailPurchase;
  final void Function(AdaptyUIFlowView)? onDidStartRestore;
  final void Function(AdaptyUIFlowView, AdaptyProfile)? onDidFinishRestore;
  final void Function(AdaptyUIFlowView, AdaptyError)? onDidFailRestore;

  /// Called when the flow reports an error. Most errors leave the flow running in the widget (see
  /// [AdaptyUIFlowsEventsObserver.flowViewDidReceiveError]): keep the widget. If the flow's script
  /// fails before its first screen, the widget stays empty.
  ///
  /// It is also called once, with the widget left empty, when the flow can't be shown: on iOS below
  /// iOS 16 with [AdaptyErrorCode.platformNotSupported], and on both platforms when the flow fails
  /// to load. The code then is, on iOS, the one [AdaptyUI.createFlowView] fails with for that flow;
  /// on Android, for example, [AdaptyErrorCode.adaptyNotInitialized] while Adapty is not activated
  /// and [AdaptyErrorCode.wrongParam] for an unknown [customLayoutId]. The methods of the view
  /// passed with such an error fail. To retry such a load failure when it is temporary, such as
  /// [AdaptyErrorCode.networkFailed] or a call made before [Adapty.activate] has completed
  /// ([AdaptyErrorCode.adaptyUINotActivated] on iOS, [AdaptyErrorCode.adaptyNotInitialized] on
  /// Android), build the widget again under a new [Key].
  final void Function(AdaptyUIFlowView, AdaptyError)? onDidReceiveError;

  /// Called when the products fail to load. It can be called more than once, and products can
  /// still load after it. On Android, after a failure, the SDK retries the load up to 3 times,
  /// 2 seconds apart. On iOS, there is no timed retry, but the flow loads the products again each
  /// time its view appears while they are missing.
  final void Function(AdaptyUIFlowView, AdaptyError)? onDidFailLoadingProducts;

  /// Called when the web payment navigation is finished, with the product, and an error if the page
  /// couldn't be opened. On Android the product is `null` when there is an error.
  final void Function(AdaptyUIFlowView, AdaptyPaywallProduct?, AdaptyError?)? onDidFinishWebPaymentNavigation;

  /// Called when the flow emits an analytic event, with the event's name and parameters. Read
  /// numeric parameters as `num`: a whole number can arrive as `int`.
  final void Function(AdaptyUIFlowView, String, Map<String, dynamic>)? onDidReceiveAnalyticEvent;

  const AdaptyUIFlowPlatformView({
    super.key,
    required this.flow,
    required this.preferredLocales,
    this.localizationStrategy = AdaptyUILocalizationStrategy.auto,
    this.customLayoutId,
    this.loadTimeout,
    this.preloadProducts = false,
    this.androidEnableSafeArea = false,
    this.customTags,
    this.customTimers,
    this.customAssets,
    this.productPurchaseParams,
    this.startPayload,
    this.onDidAppear,
    this.onDidDisappear,
    this.onDidPerformAction,
    this.onDidSelectProduct,
    this.onDidStartPurchase,
    this.onDidFinishPurchase,
    this.onDidFailPurchase,
    this.onDidStartRestore,
    this.onDidFinishRestore,
    this.onDidFailRestore,
    this.onDidReceiveError,
    this.onDidFailLoadingProducts,
    this.onDidFinishWebPaymentNavigation,
    this.onDidReceiveAnalyticEvent,
  });

  @override
  State<AdaptyUIFlowPlatformView> createState() => _AdaptyUIFlowPlatformViewState();
}

/// Builds the creation params passed to the native flow platform view.
///
/// Kept next to the widget so the embedded view and [AdaptyUI.createFlowView]
/// serialize the same arguments; exposed for tests only.
@visibleForTesting
Map<String, dynamic> buildFlowPlatformViewCreationParams({
  required AdaptyFlow flow,
  required List<String> preferredLocales,
  AdaptyUILocalizationStrategy localizationStrategy = AdaptyUILocalizationStrategy.auto,
  String? localizationResolverId,
  String? customLayoutId,
  Duration? loadTimeout,
  bool preloadProducts = false,
  required bool androidEnableSafeArea,
  Map<String, String>? customTags,
  Map<String, DateTime>? customTimers,
  Map<String, AdaptyCustomAsset>? customAssets,
  Map<AdaptyProductIdentifier, AdaptyPurchaseParameters>? productPurchaseParams,
  Map<String, dynamic>? startPayload,
}) {
  return {
    Argument.flow: flow.jsonValue,
    ...flowViewLocalizationArguments(
      preferredLocales: preferredLocales,
      strategy: localizationStrategy,
      resolverId: localizationResolverId,
    ),
    if (customLayoutId != null) Argument.customLayoutId: customLayoutId,
    if (preloadProducts) Argument.preloadProducts: true,
    if (loadTimeout != null) Argument.loadTimeout: loadTimeout.inMilliseconds.toDouble() / 1000.0,
    Argument.enableSafeAreaPaddings: androidEnableSafeArea,
    if (customTags != null) Argument.customTags: customTags,
    if (customTimers != null)
      Argument.customTimers: customTimers.map((key, value) => MapEntry(
            key,
            value.toAdaptyValidString(),
          )),
    if (customAssets != null)
      Argument.customAssets: customAssets.entries
          .map((entry) => {
                Argument.id: entry.key,
                ...entry.value.jsonValue,
              })
          .toList(),
    if (startPayload != null) Argument.startPayload: startPayload,
    if (productPurchaseParams != null)
      Argument.productPurchaseParameters: AdaptyProductIdentifier.convertProductPurchaseParamsToJson(
        productPurchaseParams,
      ),
  };
}

class _AdaptyUIFlowPlatformViewState extends State<AdaptyUIFlowPlatformView>
    implements AdaptyUIFlowsEventsObserver, AdaptyEmbeddedFlowActions {
  String? _viewId;

  /// The runtime the observer was registered in; it is removed from the same one.
  AdaptyRuntime? _runtime;

  /// The runtime the localization resolver of the widget was registered in, and its id; null when the widget was
  /// created with a built-in strategy.
  AdaptyRuntime? _localizationRuntime;
  String? _localizationResolverId;

  @override
  void initState() {
    super.initState();
    // The id goes out once, with the creation parameters, and the native side can ask again with it when Android sets
    // the view up again; so it stays reserved for the widget, and the resolver reads the widget when it is asked.
    if (widget.localizationStrategy.customResolver != null) {
      final runtime = AdaptyRuntime.current;
      _localizationRuntime = runtime;
      _localizationResolverId = runtime.ui.localizationResolvers.register(_forwardLocalization);
    }
  }

  String? _forwardLocalization(List<String> preferred, AdaptyUILocalizationSource source) =>
      widget.localizationStrategy.customResolver?.call(preferred, source);

  void _onPlatformViewCreated(int id) {
    final viewId = '$adaptyEmbeddedViewIdPrefix$id';
    final runtime = AdaptyRuntime.current;
    // A build that failed replaced the earlier native view with an error widget, and a later build created this one:
    // the earlier view is gone, so stop listening under its id where it was registered.
    final previousViewId = _viewId;
    if (previousViewId != null && previousViewId != viewId) {
      _runtime?.ui.eventsProxy.unregisterFlowEventsListener(previousViewId);
    }
    _viewId = viewId;
    _runtime = runtime;
    runtime.ui.eventsProxy.registerFlowEventsListener(this, viewId);
  }

  @override
  void dispose() {
    final viewId = _viewId;
    final runtime = _runtime;
    if (viewId != null && runtime != null) {
      runtime.ui.eventsProxy.unregisterFlowEventsListener(viewId);
    }
    final resolverId = _localizationResolverId;
    if (resolverId != null) {
      _localizationRuntime?.ui.localizationResolvers.unregister(resolverId);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final creationParams = buildFlowPlatformViewCreationParams(
      flow: widget.flow,
      preferredLocales: widget.preferredLocales,
      localizationStrategy: widget.localizationStrategy,
      localizationResolverId: _localizationResolverId,
      customLayoutId: widget.customLayoutId,
      loadTimeout: widget.loadTimeout,
      preloadProducts: widget.preloadProducts,
      androidEnableSafeArea: widget.androidEnableSafeArea,
      customTags: widget.customTags,
      customTimers: widget.customTimers,
      customAssets: widget.customAssets,
      productPurchaseParams: widget.productPurchaseParams,
      startPayload: widget.startPayload,
    );
    // Encoded once, before the kind of view is chosen, so that creation params that can't be encoded as JSON fail the
    // build on every platform, the host included.
    final encodedCreationParams = json.encode(creationParams);

    final viewKind = AdaptyRuntime.current.environment.platform.viewKind;
    if (viewKind == AdaptyPlatformViewKind.uiKit) {
      return UiKitView(
        viewType: 'adaptyui_flow_platform_view',
        onPlatformViewCreated: _onPlatformViewCreated,
        creationParams: encodedCreationParams,
        creationParamsCodec: const StandardMessageCodec(),
      );
    } else if (viewKind == AdaptyPlatformViewKind.android) {
      return AndroidView(
        viewType: 'adaptyui_flow_platform_view',
        onPlatformViewCreated: _onPlatformViewCreated,
        creationParams: encodedCreationParams,
        creationParamsCodec: const StandardMessageCodec(),
      );
    } else {
      return const SizedBox.shrink();
    }
  }

  @override
  void flowViewDidAppear(AdaptyUIFlowView view) => widget.onDidAppear?.call(view);

  @override
  void flowViewDidDisappear(AdaptyUIFlowView view) => widget.onDidDisappear?.call(view);

  /// Read when each action arrives, so it follows the widget the state was last built with.
  @override
  bool get handlesActions => widget.onDidPerformAction != null;

  @override
  void flowViewDidPerformAction(AdaptyUIFlowView view, AdaptyUIAction action) => widget.onDidPerformAction?.call(view, action);

  @override
  void flowViewDidSelectProduct(AdaptyUIFlowView view, String productId) => widget.onDidSelectProduct?.call(view, productId);

  @override
  void flowViewDidStartPurchase(AdaptyUIFlowView view, AdaptyPaywallProduct product) => widget.onDidStartPurchase?.call(view, product);

  @override
  void flowViewDidFinishPurchase(
    AdaptyUIFlowView view,
    AdaptyPaywallProduct product,
    AdaptyPurchaseResult purchaseResult,
  ) =>
      widget.onDidFinishPurchase?.call(view, product, purchaseResult);

  @override
  void flowViewDidFailPurchase(AdaptyUIFlowView view, AdaptyPaywallProduct product, AdaptyError error) => widget.onDidFailPurchase?.call(view, product, error);

  @override
  void flowViewDidStartRestore(AdaptyUIFlowView view) => widget.onDidStartRestore?.call(view);

  @override
  void flowViewDidFinishRestore(AdaptyUIFlowView view, AdaptyProfile profile) => widget.onDidFinishRestore?.call(view, profile);

  @override
  void flowViewDidFailRestore(AdaptyUIFlowView view, AdaptyError error) => widget.onDidFailRestore?.call(view, error);

  @override
  void flowViewDidReceiveError(AdaptyUIFlowView view, AdaptyError error) => widget.onDidReceiveError?.call(view, error);

  @override
  void flowViewDidFailLoadingProducts(AdaptyUIFlowView view, AdaptyError error) => widget.onDidFailLoadingProducts?.call(view, error);

  @override
  void flowViewDidFinishWebPaymentNavigation(
    AdaptyUIFlowView view,
    AdaptyPaywallProduct? product,
    AdaptyError? error,
  ) =>
      widget.onDidFinishWebPaymentNavigation?.call(view, product, error);

  @override
  void flowViewDidReceiveAnalyticEvent(AdaptyUIFlowView view, String name, Map<String, dynamic> params) =>
      widget.onDidReceiveAnalyticEvent?.call(view, name, params);
}
