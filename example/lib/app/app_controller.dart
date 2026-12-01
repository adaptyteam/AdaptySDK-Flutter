import 'dart:async';

import 'package:adapty_flutter/adapty_flutter.dart';
import 'package:flutter/foundation.dart';

import 'app_adapty_service.dart';
import 'app_constants.dart';
import 'user_manager.dart';

class AppController extends ChangeNotifier {
  AppController({required UserManager userManager, AppAdaptyService? adapty, AppAdaptyUIService? adaptyUI})
    : _userManager = userManager,
      _adapty = adapty ?? DefaultAppAdaptyService(),
      _adaptyUI = adaptyUI ?? DefaultAppAdaptyUIService();

  final UserManager _userManager;
  final AppAdaptyService _adapty;
  final AppAdaptyUIService _adaptyUI;

  StreamSubscription<AdaptyProfile>? _profileSubscription;
  _ModalFlowObserver? _modalFlowObserver;

  bool configurationInvalid = false;
  bool isInitializing = false;
  bool isInitialized = false;
  bool isLoadingFlow = false;
  bool isReloadingProfile = false;
  bool isRestoringPurchases = false;
  bool isSendingAttribution = false;
  bool isPresentingFlow = false;
  bool isUpdatingIdentity = false;

  int _identityRevision = 0;
  int _profileRequestSequence = 0;
  int _profileUpdateSequence = 0;
  int _flowRequestSequence = 0;
  int _restoreRequestSequence = 0;
  int _attributionRequestSequence = 0;
  int _errorOperationSequence = 0;

  String? userId;
  String? errorMessage;
  AdaptyProfile? profile;
  AdaptyFlow? flow;

  /// Where the preferred locales of the next flow view (modal or embedded)
  /// come from. The device languages are the recommended choice.
  FlowLocalesChoice flowLocalesChoice = FlowLocalesChoice.deviceLanguages;

  /// How the flow view matches the preferred locales to the localizations of
  /// the flow.
  FlowStrategyChoice strategyChoice = FlowStrategyChoice.auto;

  /// The localization the most recent flow view was built with, as reported by
  /// `AdaptyUIFlowView.locale`. `null` until a view has been built.
  String? flowViewLocale;

  bool get canUseSdk => isInitialized && !isInitializing && !isUpdatingIdentity && !configurationInvalid;

  bool get isPremiumUser => profile?.accessLevels[AppConstants.accessLevelId]?.isActive ?? false;

  Future<void> initialize() async {
    if (isInitializing || isInitialized) {
      return;
    }

    // Placeholder credentials are an expected state with a dedicated screen, so
    // this is a plain check rather than an assertion.
    configurationInvalid = !AppConstants.hasValidConfiguration;
    if (configurationInvalid) {
      notifyListeners();
      return;
    }

    final errorOperation = _claimErrorOperation();
    isInitializing = true;
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();

    try {
      userId = await _userManager.currentUserId();

      var isActivated = false;
      if (kDebugMode) {
        isActivated = await _adapty.isActivated();
      }

      if (isActivated) {
        _adapty.setupAfterHotRestart();
      } else {
        final configuration = AdaptyConfiguration(apiKey: AppConstants.adaptyApiKey)
          ..withCustomerUserIdIfPresent(userId)
          ..withLogLevel(AdaptyLogLevel.info)
          ..withActivateUI(true);

        await _adapty.activate(configuration);
      }

      _profileSubscription = _adapty.didUpdateProfileStream.listen(_applyProfile);

      await _refreshProfileAndFlow(errorOperation: errorOperation);

      isInitialized = true;
    } catch (error) {
      _setErrorIfOwned(errorOperation, _messageFor(error));
    } finally {
      isInitializing = false;
      notifyListeners();
    }
  }

  Future<void> reloadProfile() async {
    if (configurationInvalid || isUpdatingIdentity) {
      return;
    }

    final errorOperation = _claimErrorOperation();
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();

    final revision = _identityRevision;
    final result = await _loadProfile(revision);
    if (result.isCurrent && _setErrorIfOwned(errorOperation, result.error)) {
      notifyListeners();
    }
  }

  Future<void> loadFlow() async {
    if (configurationInvalid || isUpdatingIdentity) {
      return;
    }

    final errorOperation = _claimErrorOperation();
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();

    final revision = _identityRevision;
    final result = await _loadFlow(revision);
    if (result.isCurrent && _setErrorIfOwned(errorOperation, result.error)) {
      notifyListeners();
    }
  }

  Future<void> login(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty || !canUseSdk || isPresentingFlow || _modalFlowObserver != null) {
      return;
    }

    await _updateIdentity(
      newUserId: trimmed,
      nativeAction: () => _adapty.identify(trimmed),
      persistAction: () => _userManager.login(trimmed),
    );
  }

  Future<void> logout() async {
    if (!canUseSdk || isPresentingFlow || _modalFlowObserver != null) {
      return;
    }

    await _updateIdentity(newUserId: null, nativeAction: _adapty.logout, persistAction: _userManager.logout);
  }

  Future<void> restorePurchases() async {
    if (!canUseSdk) {
      return;
    }

    final revision = _identityRevision;
    final request = ++_restoreRequestSequence;
    final profileUpdateAtStart = _profileUpdateSequence;
    final errorOperation = _claimErrorOperation();
    bool ownsRequest() => _isCurrentRevision(revision) && request == _restoreRequestSequence;
    bool canPublishResult() => ownsRequest() && profileUpdateAtStart == _profileUpdateSequence;

    isRestoringPurchases = true;
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();

    try {
      final restoredProfile = await _adapty.restorePurchases();
      if (canPublishResult()) {
        _applyProfile(restoredProfile, notify: false);
      }
    } catch (error) {
      if (canPublishResult()) {
        _setErrorIfOwned(errorOperation, _messageFor(error));
      }
    } finally {
      if (ownsRequest()) {
        isRestoringPurchases = false;
        notifyListeners();
      }
    }
  }

  /// Sends [AppConstants.demoAttribution] as a `custom` provider, then reloads
  /// the profile. The backend applies attribution asynchronously, so
  /// `appliedExternalAttributionProviders` may catch up on a later reload.
  Future<void> sendExternalAttribution() async {
    if (!canUseSdk || isSendingAttribution) {
      return;
    }

    final revision = _identityRevision;
    final request = ++_attributionRequestSequence;
    final errorOperation = _claimErrorOperation();
    // A request that outlives an identity transition must not touch the flag
    // or the banner: a newer request for the new identity may already own them.
    bool ownsRequest() => _isCurrentRevision(revision) && request == _attributionRequestSequence;

    isSendingAttribution = true;
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();

    var sent = false;
    try {
      await _adapty.updateExternalAttribution(
        AppConstants.demoAttribution,
        provider: AdaptyExternalAttributionProvider.custom,
      );
      sent = true;
    } catch (error) {
      if (ownsRequest()) {
        _setErrorIfOwned(errorOperation, _contextualError('Attribution', error));
      }
    } finally {
      if (ownsRequest()) {
        isSendingAttribution = false;
        notifyListeners();
      }
    }

    if (sent && ownsRequest()) {
      await reloadProfile();
    }
  }

  Future<void> presentFlowModally({required List<String> deviceLanguages, required String appLanguage}) async {
    if (!canUseSdk || isPresentingFlow || _modalFlowObserver != null) {
      return;
    }

    final errorOperation = _claimErrorOperation();
    isPresentingFlow = true;
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();

    try {
      final currentFlow = flow ?? await _adapty.getFlow(placementId: AppConstants.placementId);
      flow = currentFlow;

      final view = await _adaptyUI.createFlowView(
        flow: currentFlow,
        preferredLocales: preferredLocales(deviceLanguages: deviceLanguages, appLanguage: appLanguage),
        localizationStrategy: localizationStrategy,
      );
      recordFlowView(view);
      final observer = _ModalFlowObserver(
        viewId: view.id,
        adaptyUI: _adaptyUI,
        onDisappear: _clearModalFlowObserver,
        onProfile: _applyProfile,
        onError: reportError,
      );
      _modalFlowObserver = observer;
      _adaptyUI.setFlowsEventsObserver(observer);
      await view.present();
    } catch (error) {
      _clearModalFlowObserver();
      _setErrorIfOwned(errorOperation, _messageFor(error));
    } finally {
      isPresentingFlow = false;
      notifyListeners();
    }
  }

  void applyProfileFromFlow(AdaptyProfile value) {
    _applyProfile(value);
  }

  /// The preferred locales for the next flow view, as the current choice
  /// builds them from the languages of the device and the language of the app.
  List<String> preferredLocales({required List<String> deviceLanguages, required String appLanguage}) {
    return switch (flowLocalesChoice._kind) {
      _FlowLocalesKind.deviceLanguages => List.unmodifiable(deviceLanguages),
      _FlowLocalesKind.appLanguage => [appLanguage],
      _FlowLocalesKind.flowDefault => const [],
      _FlowLocalesKind.custom => flowLocalesChoice._tags,
    };
  }

  /// The strategy for the next flow view, as the current choice builds it.
  AdaptyUILocalizationStrategy get localizationStrategy => switch (strategyChoice) {
    FlowStrategyChoice.auto => AdaptyUILocalizationStrategy.auto,
    FlowStrategyChoice.system => AdaptyUILocalizationStrategy.system,
    FlowStrategyChoice.legacy => AdaptyUILocalizationStrategy.legacy,
    FlowStrategyChoice.customResolver => const AdaptyUILocalizationStrategy.custom(firstPreferredLanguageOfTheFlow),
  };

  void setFlowLocalesChoice(FlowLocalesChoice value) {
    if (value == flowLocalesChoice) {
      return;
    }

    flowLocalesChoice = value;
    notifyListeners();
  }

  void setStrategyChoice(FlowStrategyChoice value) {
    if (value == strategyChoice) {
      return;
    }

    strategyChoice = value;
    notifyListeners();
  }

  /// Remembers the localization a flow view was built with. Called for the
  /// modal view right after it is created and for the embedded view when it
  /// appears.
  void recordFlowView(AdaptyUIFlowView view) {
    if (flowViewLocale == view.locale) {
      return;
    }

    flowViewLocale = view.locale;
    notifyListeners();
  }

  void reportError(Object error) {
    final errorOperation = _claimErrorOperation();
    _setErrorIfOwned(errorOperation, _messageFor(error));
    notifyListeners();
  }

  void clearError() {
    final errorOperation = _claimErrorOperation();
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();
  }

  Future<void> _updateIdentity({
    required String? newUserId,
    required Future<void> Function() nativeAction,
    required Future<void> Function() persistAction,
  }) async {
    final errorOperation = _claimErrorOperation();
    isUpdatingIdentity = true;
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();

    try {
      try {
        await nativeAction();
      } catch (error) {
        _setErrorIfOwned(errorOperation, _contextualError('Identity', error));
        return;
      }

      _publishIdentityTransition(newUserId, errorOperation);

      final errors = <String>[];
      try {
        await persistAction();
      } catch (error) {
        errors.add(_contextualError('Local identity', error));
      }

      await _refreshProfileAndFlow(errorOperation: errorOperation, initialErrors: errors);
    } finally {
      isUpdatingIdentity = false;
      notifyListeners();
    }
  }

  void _publishIdentityTransition(String? newUserId, int errorOperation) {
    _identityRevision += 1;
    _profileRequestSequence += 1;
    _flowRequestSequence += 1;
    _restoreRequestSequence += 1;
    _attributionRequestSequence += 1;
    userId = newUserId;
    profile = null;
    flow = null;
    flowViewLocale = null;
    isReloadingProfile = false;
    isLoadingFlow = false;
    isRestoringPurchases = false;
    isSendingAttribution = false;
    _setErrorIfOwned(errorOperation, null);
    notifyListeners();
  }

  Future<void> _refreshProfileAndFlow({required int errorOperation, List<String> initialErrors = const []}) async {
    final revision = _identityRevision;
    final errors = <String>[...initialErrors];
    if (_setErrorIfOwned(errorOperation, _joinedErrors(errors))) {
      notifyListeners();
    }

    final profileResult = await _loadProfile(revision);
    if (!profileResult.isCurrent) {
      return;
    }
    if (profileResult.error != null) {
      errors.add(profileResult.error!);
    }

    final flowResult = await _loadFlow(revision);
    if (!flowResult.isCurrent) {
      return;
    }
    if (flowResult.error != null) {
      errors.add(flowResult.error!);
    }

    if (_setErrorIfOwned(errorOperation, _joinedErrors(errors))) {
      notifyListeners();
    }
  }

  Future<({String? error, bool isCurrent})> _loadProfile(int revision) async {
    if (!_isCurrentRevision(revision)) {
      return (error: null, isCurrent: false);
    }

    final request = ++_profileRequestSequence;
    final profileUpdateAtStart = _profileUpdateSequence;
    bool isCurrentRequest() => _isCurrentRevision(revision) && request == _profileRequestSequence;
    bool canPublishResult() => isCurrentRequest() && profileUpdateAtStart == _profileUpdateSequence;

    isReloadingProfile = true;
    notifyListeners();

    try {
      final loadedProfile = await _adapty.getProfile();
      if (canPublishResult()) {
        _applyProfile(loadedProfile, notify: false);
      }
      return (error: null, isCurrent: isCurrentRequest());
    } catch (error) {
      return (error: canPublishResult() ? _contextualError('Profile', error) : null, isCurrent: isCurrentRequest());
    } finally {
      if (isCurrentRequest()) {
        isReloadingProfile = false;
        notifyListeners();
      }
    }
  }

  Future<({String? error, bool isCurrent})> _loadFlow(int revision) async {
    if (!_isCurrentRevision(revision)) {
      return (error: null, isCurrent: false);
    }

    final request = ++_flowRequestSequence;
    bool isCurrentRequest() => _isCurrentRevision(revision) && request == _flowRequestSequence;

    isLoadingFlow = true;
    notifyListeners();

    try {
      final loadedFlow = await _adapty.getFlow(placementId: AppConstants.placementId);
      if (isCurrentRequest()) {
        flow = loadedFlow;
      }
      return (error: null, isCurrent: isCurrentRequest());
    } catch (error) {
      return (error: isCurrentRequest() ? _contextualError('Flow', error) : null, isCurrent: isCurrentRequest());
    } finally {
      if (isCurrentRequest()) {
        isLoadingFlow = false;
        notifyListeners();
      }
    }
  }

  bool _applyProfile(AdaptyProfile value, {bool notify = true}) {
    if (value.customerUserId != userId) {
      return false;
    }

    _profileUpdateSequence += 1;
    profile = value;
    if (notify) {
      notifyListeners();
    }
    return true;
  }

  bool _isCurrentRevision(int revision) => revision == _identityRevision;

  int _claimErrorOperation() => ++_errorOperationSequence;

  bool _setErrorIfOwned(int operation, String? value) {
    if (operation != _errorOperationSequence) {
      return false;
    }

    errorMessage = value;
    return true;
  }

  String? _joinedErrors(List<String> errors) => errors.isEmpty ? null : errors.join('\n\n');

  String _contextualError(String context, Object error) => '$context: ${_messageFor(error)}';

  String _messageFor(Object error) {
    if (error is AdaptyError) {
      final detail = error.detail;
      return 'Adapty error ${error.code}: ${error.message}${detail == null ? '' : '\n$detail'}';
    }

    return error.toString();
  }

  @override
  void dispose() {
    _profileSubscription?.cancel();
    _clearModalFlowObserver();
    super.dispose();
  }

  void _clearModalFlowObserver() {
    if (_modalFlowObserver == null) {
      return;
    }

    _modalFlowObserver = null;
    _adaptyUI.setFlowsEventsObserver(null);
  }
}

class _ModalFlowObserver extends AdaptyUIFlowsEventsObserver {
  _ModalFlowObserver({
    required this.viewId,
    required AppAdaptyUIService adaptyUI,
    required VoidCallback onDisappear,
    required ValueChanged<AdaptyProfile> onProfile,
    required void Function(Object error) onError,
  }) : _adaptyUI = adaptyUI,
       _onDisappear = onDisappear,
       _onProfile = onProfile,
       _onError = onError;

  final String viewId;
  final AppAdaptyUIService _adaptyUI;
  final VoidCallback _onDisappear;
  final ValueChanged<AdaptyProfile> _onProfile;
  final void Function(Object error) _onError;

  @override
  void flowViewDidDisappear(AdaptyUIFlowView view) {
    if (_isCurrentView(view)) {
      _onDisappear();
    }
  }

  @override
  void flowViewDidPerformAction(AdaptyUIFlowView view, AdaptyUIAction action) {
    if (!_isCurrentView(view)) {
      return;
    }

    switch (action) {
      case const CloseAction():
      case const AndroidSystemBackAction():
        unawaited(view.dismiss());
        break;
      case OpenUrlAction(:final url, :final openIn):
        unawaited(_adaptyUI.openUrl(url, openIn: openIn));
        break;
      default:
        break;
    }
  }

  @override
  void flowViewDidFinishPurchase(
    AdaptyUIFlowView view,
    AdaptyPaywallProduct product,
    AdaptyPurchaseResult purchaseResult,
  ) {
    if (_isCurrentView(view) && purchaseResult is AdaptyPurchaseResultSuccess) {
      _onProfile(purchaseResult.profile);
    }
  }

  @override
  void flowViewDidFinishRestore(AdaptyUIFlowView view, AdaptyProfile profile) {
    if (_isCurrentView(view)) {
      _onProfile(profile);
    }
  }

  @override
  void flowViewDidFailPurchase(AdaptyUIFlowView view, AdaptyPaywallProduct product, AdaptyError error) {
    if (_isCurrentView(view)) {
      _onError(error);
    }
  }

  @override
  void flowViewDidFailRestore(AdaptyUIFlowView view, AdaptyError error) {
    if (_isCurrentView(view)) {
      _onError(error);
    }
  }

  @override
  void flowViewDidReceiveError(AdaptyUIFlowView view, AdaptyError error) {
    if (_isCurrentView(view)) {
      unawaited(view.dismiss());
      _onError(error);
    }
  }

  @override
  void flowViewDidFailLoadingProducts(AdaptyUIFlowView view, AdaptyError error) {
    if (_isCurrentView(view)) {
      _onError(error);
    }
  }

  @override
  void flowViewDidFinishWebPaymentNavigation(AdaptyUIFlowView view, AdaptyPaywallProduct? product, AdaptyError? error) {
    if (_isCurrentView(view) && error != null) {
      _onError(error);
    }
  }

  bool _isCurrentView(AdaptyUIFlowView view) => view.id == viewId;
}

extension on AdaptyConfiguration {
  void withCustomerUserIdIfPresent(String? customerUserId) {
    final value = customerUserId?.trim();
    if (value == null || value.isEmpty) {
      return;
    }

    withCustomerUserId(value);
  }
}

enum _FlowLocalesKind { deviceLanguages, appLanguage, flowDefault, custom }

/// Where the preferred locales of a flow view come from.
final class FlowLocalesChoice {
  const FlowLocalesChoice._(this._kind, [this._tags = const []]);

  /// The languages of the device, in the order the user ranks them.
  static const deviceLanguages = FlowLocalesChoice._(_FlowLocalesKind.deviceLanguages);

  /// The language the app itself is shown in.
  static const appLanguage = FlowLocalesChoice._(_FlowLocalesKind.appLanguage);

  /// An empty list, which leaves the choice to the flow's default localization.
  static const flowDefault = FlowLocalesChoice._(_FlowLocalesKind.flowDefault);

  /// A list of language tags typed in by hand.
  const FlowLocalesChoice.custom(List<String> tags) : this._(_FlowLocalesKind.custom, tags);

  /// The custom list written as tags separated by commas; blanks are dropped.
  factory FlowLocalesChoice.customFromText(String text) => FlowLocalesChoice.custom([
    for (final part in text.split(','))
      if (part.trim().isNotEmpty) part.trim(),
  ]);

  final _FlowLocalesKind _kind;
  final List<String> _tags;

  /// The tags of a custom list, empty for the other choices.
  List<String> get customTags => _tags;

  String get label => switch (_kind) {
    _FlowLocalesKind.deviceLanguages => 'Device languages',
    _FlowLocalesKind.appLanguage => 'App language',
    _FlowLocalesKind.flowDefault => 'Flow default',
    _FlowLocalesKind.custom => 'Custom list',
  };

  bool get isCustom => _kind == _FlowLocalesKind.custom;

  @override
  bool operator ==(Object other) =>
      other is FlowLocalesChoice && other._kind == _kind && listEquals(other._tags, _tags);

  @override
  int get hashCode => Object.hash(_kind, Object.hashAll(_tags));
}

/// How a flow view matches the preferred locales to the localizations of the flow.
enum FlowStrategyChoice {
  auto('Auto'),
  system('System'),
  legacy('Legacy'),
  customResolver('Custom resolver');

  const FlowStrategyChoice(this.label);

  final String label;
}

/// The example resolver of the custom strategy: for each preferred locale in
/// turn, the localization of the flow with that exact id (ignoring case), else
/// the first one with the same language code (`de-AT` finds `de`, and `pt-BR`
/// prefers `pt-BR` over `pt-PT`). `null` leaves the choice to the fallback.
String? firstPreferredLanguageOfTheFlow(List<String> preferredLocales, AdaptyUILocalizationSource source) {
  String languageOf(String tag) => tag.split(RegExp('[-_]')).first.toLowerCase();

  for (final preferred in preferredLocales) {
    for (final available in source.locales) {
      if (available.toLowerCase() == preferred.toLowerCase()) {
        return available;
      }
    }

    final language = languageOf(preferred);
    for (final available in source.locales) {
      if (languageOf(available) == language) {
        return available;
      }
    }
  }
  return null;
}
