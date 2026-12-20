// ignore_for_file: deprecated_member_use_from_same_package
part of 'adapty.dart';

class AdaptyUI {
  static final AdaptyUI _instance = AdaptyUI._internal();

  factory AdaptyUI() => _instance;

  AdaptyUI._internal();

  /// Sets the handler for system requests that flows make: OS permission prompts and App Store / Google Play review
  /// requests.
  ///
  /// A flow that asks for a permission waits for an answer. The SDK always sends exactly one answer per request:
  /// - the result your [AdaptyUISystemRequestsHandler.handlePermission] returns;
  /// - `denied` when no handler is set at the moment of the request (a handler set later does not answer earlier
  ///   requests);
  /// - `denied` when your handler throws or returns a failed `Future`, or when the SDK can't read the request.
  ///
  /// The SDK doesn't time out: the flow waits until your `Future` completes, so always complete it.
  /// Without a handler, review requests show the native review prompt ([requestAppReview]).
  /// With a handler, review requests go to [AdaptyUISystemRequestsHandler.handleAppReviewRequest], which does nothing
  /// unless you override it.
  /// Set the handler before you present flows, for example right after `Adapty().activate()`.
  ///
  /// On Android, every FlutterEngine where you call `Adapty().activate()` (or `setupAfterHotRestart()`) receives the
  /// permission and review requests of every flow presented with [AdaptyUIFlowView.present]; set the handler in each
  /// such engine: an engine without one answers a permission request `denied` right away and shows the native review
  /// prompt itself, and the first permission answer wins: the answer of the other engine is dropped. A flow shown by
  /// [AdaptyUIFlowPlatformView] sends its requests only to the engine that created the widget.
  void setSystemRequestsHandler(AdaptyUISystemRequestsHandler handler) {
    AdaptyLogger.write(AdaptyLogLevel.verbose, 'AdaptyUI.setSystemRequestsHandler()');
    AdaptyRuntime.current.ui.systemRequestsHandler = handler;
  }

  /// Sets the resolver that makes purchases and restores for flows in Observer mode.
  ///
  /// Required in Observer mode: the flow waits for `onFinishPurchase` / `onFinishRestore`, which the
  /// SDK never calls for you, so without a resolver, or if it throws, the purchase or restore never
  /// finishes; the SDK logs a warning (no resolver) or an error (it threw). Only a synchronous throw
  /// is caught: an error of an `async` method, even before its first `await`, goes to your app's
  /// zone, and the SDK logs nothing.
  void setObserverModeResolver(AdaptyUIObserverModeResolver resolver) {
    AdaptyLogger.write(AdaptyLogLevel.verbose, 'AdaptyUI.setObserverModeResolver()');
    AdaptyRuntime.current.ui.observerModeResolver = resolver;
  }

  void registerFlowEventsListener(AdaptyUIFlowsEventsObserver observer, String viewId) {
    AdaptyRuntime.current.ui.eventsProxy.registerFlowEventsListener(observer, viewId);
  }

  void unregisterFlowEventsListener(String viewId) {
    AdaptyRuntime.current.ui.eventsProxy.unregisterFlowEventsListener(viewId);
  }

  @Deprecated('Starting Adapty SDK 4.0.0, Onboarding Feature is deprecated. Please consider migrating to Flows')
  void registerOnboardingEventsListener(AdaptyUIOnboardingsEventsObserver observer, String viewId) {
    AdaptyRuntime.current.ui.eventsProxy.registerOnboardingEventsListener(observer, viewId);
  }

  @Deprecated('Starting Adapty SDK 4.0.0, Onboarding Feature is deprecated. Please consider migrating to Flows')
  void unregisterOnboardingEventsListener(String viewId) {
    AdaptyRuntime.current.ui.eventsProxy.unregisterOnboardingEventsListener(viewId);
  }

  /// Use this method to set the AdaptyUI flows events observer.
  ///
  /// Pass `null` to detach the previously set observer (e.g. on cleanup),
  /// so the SDK no longer holds a reference to it.
  ///
  /// Without an observer, the SDK handles flow events by default:
  /// - it dismisses a flow created by [createFlowView] on [CloseAction];
  /// - it opens the URL of an [OpenUrlAction], except for a flow shown by an
  ///   [AdaptyUIFlowPlatformView] with `onDidPerformAction`, which gets the action instead;
  /// - it leaves the flow on screen after an error;
  /// - it doesn't handle [AndroidSystemBackAction], which a flow created by [createFlowView] sends
  ///   when its screen has no Back action of its own: then the system Back button doesn't close
  ///   the flow. For an [AdaptyUIFlowPlatformView], see that widget.
  void setFlowsEventsObserver(AdaptyUIFlowsEventsObserver? observer) {
    AdaptyLogger.write(AdaptyLogLevel.verbose, 'AdaptyUI.setFlowsEventsObserver()');
    AdaptyRuntime.current.ui.eventsProxy.flowsEventsObserver = observer;
  }

  /// Use this method to set the AdaptyUI onboardings events observer.
  ///
  /// Pass `null` to detach the previously set observer (e.g. on cleanup),
  /// so the SDK no longer holds a reference to it.
  @Deprecated('Starting Adapty SDK 4.0.0, Onboarding Feature is deprecated. Please consider migrating to Flows')
  void setOnboardingsEventsObserver(AdaptyUIOnboardingsEventsObserver? observer) {
    AdaptyLogger.write(AdaptyLogLevel.verbose, 'AdaptyUI.setOnboardingsEventsObserver()');
    AdaptyRuntime.current.ui.eventsProxy.onboardingsEventsObserver = observer;
  }

  /// Right after receiving ``AdaptyFlow``, you can create the corresponding ``AdaptyUIFlowView`` to present it afterwards.
  ///
  /// Flows require iOS 16 or later; below that the call fails with
  /// [AdaptyErrorCode.platformNotSupported].
  ///
  /// Custom elements are drawn by the resolver your app registers in native code with
  /// `AdaptyUI.setCustomElementsResolver`, not by Flutter widgets. On Android, add
  /// `io.adapty:android-ui` to your app module without a version, which this package sets, and
  /// without the Adapty BOM.
  ///
  /// **Parameters**
  /// - [flow]: an [AdaptyFlow] object, for which you are trying to get a controller.
  /// - [preferredLocales]: the locales to show the flow in, most preferred first, such as `['pt-BR', 'en']`.
  /// [localizationStrategy] matches them to the localizations of the flow. With `[]` a built-in strategy shows the
  /// flow in its default localization. To follow the languages of the device, pass
  /// `WidgetsBinding.instance.platformDispatcher.locales.map((l) => l.toLanguageTag()).toList()`; to follow the
  /// language of your app, `[Localizations.localeOf(context).toLanguageTag()]`; to show English when the flow has it,
  /// `['en']`. Strings missing from the chosen localization are filled in from the default one.
  /// - [localizationStrategy]: how [preferredLocales] are matched to the localizations of the flow;
  /// [AdaptyUILocalizationStrategy.auto] by default. A custom resolver is asked while this call runs.
  /// - [customLayoutId]: the custom ID of a grid configured for this flow in the Adapty Flow Builder,
  /// to render instead of the grid selected automatically for the current device. Pass `null` to keep the
  /// automatic selection. The ID is matched exactly as given; an unknown ID fails with an [AdaptyError].
  /// - [preloadProducts]: if `true`, this call completes only after the flow's products have
  /// loaded or failed to load, so prices show as soon as the view is presented. A failure does
  /// not fail the call; the view loads them again when it appears. With `false` the call does not
  /// wait for them.
  /// - [loadTimeout]: how long the SDK waits for the view configuration of the flow before it loads it another way,
  /// 5 seconds by default; less than 1 second counts as 1.
  /// - [androidEnableSafeArea]: Android only. If `true`, the flow view applies the safe-area insets as paddings. Has no effect on iOS. Defaults to `true`.
  /// - [customTags]: the text for each custom tag of the flow, by tag name.
  /// A tag whose name starts with `VC_` shows the balance of a virtual currency of the user, and the text you pass for
  /// it is not used.
  /// - [customTimers]: the end of each custom timer of the flow, by timer id, sent in UTC to the millisecond.
  /// - [customAssets]: the asset for each custom asset of the flow, by asset id. An asset that can't be
  /// encoded fails the call with an [AdaptyError] with [AdaptyErrorCode.wrongParam] before anything is sent.
  /// On iOS, a Flutter asset that isn't found also fails the call with [AdaptyErrorCode.wrongParam].
  /// - [productPurchaseParams]: A map that contains purchase parameters for specific products.
  /// The key is an [AdaptyProductIdentifier] and the value is [AdaptyPurchaseParameters] containing purchase-specific configuration.
  /// - [startPayload]: data for the script of the flow, which reads it from `SDKEnv.startPayload` when the flow
  /// starts. It holds JSON values: `null`, `bool`, finite numbers, `String`, and lists and maps with `String` keys of
  /// these. A payload that can't be encoded fails the call with an [AdaptyError] with
  /// [AdaptyErrorCode.wrongParam] before anything is sent. The script normally starts when the view is created, not
  /// when it is presented: send later changes with [sendAppMessage].
  ///
  /// **Returns**
  /// - an [AdaptyUIFlowView] object, representing the requested flow screen.
  Future<AdaptyUIFlowView> createFlowView({
    required AdaptyFlow flow,
    required List<String> preferredLocales,
    AdaptyUILocalizationStrategy localizationStrategy = AdaptyUILocalizationStrategy.auto,
    String? customLayoutId,
    Duration? loadTimeout,
    bool preloadProducts = false,
    bool androidEnableSafeArea = true,
    Map<String, String>? customTags,
    Map<String, DateTime>? customTimers,
    Map<String, AdaptyCustomAsset>? customAssets,
    Map<AdaptyProductIdentifier, AdaptyPurchaseParameters>? productPurchaseParams,
    Map<String, dynamic>? startPayload,
  }) async {
    // Encoded one by one, so an asset that cannot be sent fails with an AdaptyError naming it.
    final encodedCustomAssets = customAssets?.entries.map((entry) {
      try {
        return {
          Argument.id: entry.key,
          ...entry.value.jsonValue,
        };
      } catch (error) {
        throw AdaptyError(
          'Failed to encode custom asset "${entry.key}"',
          AdaptyErrorCode.wrongParam,
          error.toString(),
        );
      }
    }).toList();

    if (startPayload != null) {
      try {
        json.encode(startPayload);
      } catch (error) {
        throw AdaptyError('Failed to encode start payload', AdaptyErrorCode.wrongParam, error.toString());
      }
    }

    // The native side asks a custom resolver only while the view is being created.
    final resolvers = AdaptyRuntime.current.ui.localizationResolvers;
    String? resolverId;
    try {
      final customResolver = localizationStrategy.customResolver;
      if (customResolver != null) resolverId = resolvers.register(customResolver);

      return await Adapty()._invokeMethod<AdaptyUIFlowView>(
        NativeMethod.createFlowView,
        (data) {
          final viewMap = data as Map<String, dynamic>;
          return AdaptyUIFlowViewJSONBuilder.fromJsonValue(viewMap);
        },
        {
          Argument.flow: flow.jsonValue,
          ...flowViewLocalizationArguments(
            preferredLocales: preferredLocales,
            strategy: localizationStrategy,
            resolverId: resolverId,
          ),
          if (customLayoutId != null) Argument.customLayoutId: customLayoutId,
          Argument.preloadProducts: preloadProducts,
          Argument.enableSafeAreaPaddings: androidEnableSafeArea,
          if (loadTimeout != null) Argument.loadTimeout: loadTimeout.inMilliseconds.toDouble() / 1000.0,
          if (customTags != null) Argument.customTags: customTags,
          if (customTimers != null)
            Argument.customTimers: customTimers.map((key, value) => MapEntry(
                  key,
                  value.toAdaptyValidString(),
                )),
          if (encodedCustomAssets != null) Argument.customAssets: encodedCustomAssets,
          if (startPayload != null) Argument.startPayload: startPayload,
          if (productPurchaseParams != null)
            Argument.productPurchaseParameters: AdaptyProductIdentifier.convertProductPurchaseParamsToJson(
              productPurchaseParams,
            ),
        },
      );
    } finally {
      if (resolverId != null) resolvers.unregister(resolverId);
    }
  }

  @Deprecated('Starting Adapty SDK 4.0.0, Onboarding Feature is deprecated. Please consider migrating to Flows')
  Future<AdaptyUIOnboardingView> createOnboardingView({
    required AdaptyOnboarding onboarding,
    AdaptyWebPresentation externalUrlsPresentation = AdaptyWebPresentation.inAppBrowser,
  }) async {
    return Adapty()._invokeMethod<AdaptyUIOnboardingView>(
      NativeMethod.createOnboardingView,
      (data) {
        final viewMap = data as Map<String, dynamic>;
        return AdaptyUIOnboardingViewJSONBuilder.fromJsonValue(viewMap);
      },
      {
        Argument.onboarding: onboarding.jsonValue,
        Argument.externalUrlsPresentation: externalUrlsPresentation.jsonValue,
      },
    );
  }

  /// Presents [view]. On iOS, [iosPresentationStyle] picks full screen, the default, or a page
  /// sheet the user can swipe down; Android ignores it.
  ///
  /// Works only with a view created by [createFlowView]. Fails with [AdaptyErrorCode.wrongParam]
  /// for a view shown by [AdaptyUIFlowPlatformView], for a released view, for [view] while it is
  /// presented, also with the in-app browser, a dialog shown with [showDialog] or another screen
  /// over it, or while another flow view is presented. On iOS, while the presented flow has such a
  /// screen over it, another flow is shown on top. iOS also invokes
  /// [AdaptyUIFlowsEventsObserver.flowViewDidDisappear] when the in-app browser opens over the flow,
  /// so presenting the flow again from there fails.
  ///
  /// **Parameters**
  /// - [view]: the [AdaptyUIFlowView] to present.
  Future<void> presentFlowView(
    AdaptyUIFlowView view, {
    AdaptyUIIOSPresentationStyle iosPresentationStyle = AdaptyUIIOSPresentationStyle.fullScreen,
  }) async {
    return Adapty()._invokeMethod<void>(
      NativeMethod.presentFlowView,
      (data) => null,
      {
        Argument.id: view.id,
        Argument.iosPresentationStyle: iosPresentationStyle.jsonValue,
      },
    );
  }

  /// Call this function if you wish to present the view.
  ///
  /// **Parameters**
  /// - [view]: the [AdaptyUIOnboardingView] to present.
  @Deprecated('Starting Adapty SDK 4.0.0, Onboarding Feature is deprecated. Please consider migrating to Flows')
  Future<void> presentOnboardingView(
    AdaptyUIOnboardingView view, {
    AdaptyUIIOSPresentationStyle iosPresentationStyle = AdaptyUIIOSPresentationStyle.fullScreen,
  }) async {
    return Adapty()._invokeMethod<void>(
      NativeMethod.presentOnboardingView,
      (data) => null,
      {
        Argument.id: view.id,
        Argument.iosPresentationStyle: iosPresentationStyle.jsonValue,
      },
    );
  }

  /// Dismisses [view]. Works only with a view created by [createFlowView]: for a view shown by
  /// [AdaptyUIFlowPlatformView], or a released one, it fails with [AdaptyErrorCode.wrongParam]. On
  /// iOS, the in-app browser, a dialog or another screen over [view] closes with it.
  ///
  /// **Parameters**
  /// - [view]: the [AdaptyUIFlowView] to dismiss.
  /// - [destroy]: with `true`, the default, the view is released: create a new one to show the
  /// flow again. With `false` it stays alive, and [presentFlowView] resumes it where the user left
  /// it, until you release it with [destroyFlowView] or dismiss it with `destroy: true`. On
  /// Android, what its script sends while it is dismissed, such as a custom action, reaches your
  /// app only once it is presented again, and the flow can start over then, for example if your app
  /// has created 8 or more other flow views since.
  Future<void> dismissFlowView(
    AdaptyUIFlowView view, {
    bool destroy = true,
  }) async {
    return Adapty()._invokeMethod<void>(
      NativeMethod.dismissFlowView,
      (data) => null,
      {Argument.id: view.id, Argument.destroy: destroy},
    );
  }

  /// Releases [view] when you won't present it again: one never presented, or one kept alive by
  /// [dismissFlowView] with `destroy: false`. A view dismissed with `destroy: true` is already
  /// released. A presented view is closed, on iOS without the animation and together with what
  /// is over it, and the call doesn't wait for it: to close it, use [dismissFlowView] instead. On
  /// iOS, a page sheet the user swiped down also stays alive until released, but at that moment no
  /// event tells it apart from the in-app browser opening over the flow: both invoke only
  /// [AdaptyUIFlowsEventsObserver.flowViewDidDisappear]. Don't release a view on that method alone.
  ///
  /// Works only with a view created by [createFlowView]: for a view shown by
  /// [AdaptyUIFlowPlatformView], or a released one, it fails with [AdaptyErrorCode.wrongParam].
  ///
  /// **Parameters**
  /// - [view]: the [AdaptyUIFlowView] to release.
  Future<void> destroyFlowView(AdaptyUIFlowView view) async {
    return Adapty()._invokeMethod<void>(
      NativeMethod.destroyFlowView,
      (data) => null,
      {Argument.id: view.id},
    );
  }

  /// Sends [payload] to the script of the flow shown in [view] as the `applicationMsg` SDK event.
  ///
  /// Completes once the message is passed to the flow, not once the script has handled it. Await
  /// each call when the order matters. Fails with [AdaptyErrorCode.wrongParam] if `json.encode`
  /// can't encode [payload], or once [dismissFlowView] or [destroyFlowView] has released [view].
  /// A view from [createFlowView] takes messages before it is presented too. What its script sends
  /// back before the first [presentFlowView] is lost on iOS; on Android it reaches your app once
  /// the view is presented. Android can restart the script of a view that isn't on screen, for
  /// example if your app has created 8 or more other flow views since; what earlier messages
  /// changed in it is then lost. For a script that isn't running it keeps the last 16 messages.
  Future<void> sendAppMessage(AdaptyUIFlowView view, Map<String, dynamic> payload) async {
    // Encoded up front, so a value that cannot be sent fails with an AdaptyError naming the payload.
    try {
      json.encode(payload);
    } catch (error) {
      throw AdaptyError(
        'Failed to encode the app message payload',
        AdaptyErrorCode.wrongParam,
        error.toString(),
      );
    }

    return Adapty()._invokeMethod<void>(
      NativeMethod.sendAppMessage,
      (data) => null,
      {
        Argument.id: view.id,
        Argument.messageId: AdaptyRuntime.current.environment.newMessageId(),
        Argument.payload: payload,
      },
    );
  }

  @Deprecated('Starting Adapty SDK 4.0.0, Onboarding Feature is deprecated. Please consider migrating to Flows')
  Future<void> dismissOnboardingView(AdaptyUIOnboardingView view) async {
    return Adapty()._invokeMethod<void>(
      NativeMethod.dismissOnboardingView,
      (data) => null,
      {Argument.id: view.id, Argument.destroy: true},
    );
  }

  /// Call this function if you wish to present the dialog.
  ///
  /// Works with the id of a view created by [createFlowView]. For a flow shown by [AdaptyUIFlowPlatformView] it fails
  /// with an [AdaptyError] on iOS. On Android the dialog shows over the flow presented with [AdaptyUIFlowView.present],
  /// whatever the id, and fails with an [AdaptyError] when no flow is presented.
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
  Future<AdaptyUIDialogActionType> showDialog(
    String viewId, {
    String? title,
    String? content,
    required String primaryActionTitle,
    String? secondaryActionTitle,
  }) async {
    final dialog = AdaptyUIDialog(
      title: title,
      content: content,
      primaryActionTitle: primaryActionTitle,
      secondaryActionTitle: secondaryActionTitle,
    );

    return await Adapty()._invokeMethod<AdaptyUIDialogActionType>(
      NativeMethod.showDialog,
      (data) => AdaptyUIDialogActionTypeJSONBuilder.fromJsonValue(data as String),
      {
        Argument.id: viewId,
        Argument.configuration: dialog.jsonValue,
      },
    );
  }

  /// Opens a URL natively (external or in-app browser). Backs the default
  /// handling of the flow `open_url` action; can also be called directly.
  Future<void> openUrl(
    String url, {
    AdaptyWebPresentation openIn = AdaptyWebPresentation.externalBrowser,
  }) async {
    return Adapty()._invokeMethod<void>(
      NativeMethod.openUrl,
      (data) => null,
      {
        Argument.url: url,
        Argument.openIn: openIn.jsonValue,
      },
    );
  }

  /// Requests the native in-app review prompt (StoreKit on iOS). Best-effort:
  /// the OS decides whether to actually show it. Backs the default handling of
  /// the flow app-review request; can also be called directly.
  Future<void> requestAppReview() async {
    return Adapty()._invokeMethod<void>(
      NativeMethod.requestAppReview,
      (data) => null,
      const {},
    );
  }
}
