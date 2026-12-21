//
//  adapty_error_code.dart
//  Adapty
//
//  Created by Aleksei Valiano on 25.11.2022.
//

class AdaptyErrorCode {
  //////////////////////////////
  /// System StoreKit codes. ///
  //////////////////////////////

  /// Error code indicating that an unknown or unexpected error occurred.
  static const int unknown = 0;

  /// Error code indicating that the client is not allowed to perform the attempted action.
  static const int clientInvalid = 1;

  /// Error code indicating that the user canceled a payment request.
  static const int paymentCancelled = 2;

  /// Error code indicating that one of the payment parameters was not recognized by the App Store.
  static const int paymentInvalid = 3;

  /// Error code indicating that the user is not allowed to authorize payments.
  static const int paymentNotAllowed = 4;

  /// Error code indicating that the requested product is not available in the store.
  static const int storeProductNotAvailable = 5;

  /// Error code indicating that the user has not allowed access to Cloud service information.
  static const int cloudServicePermissionDenied = 6;

  /// Error code indicating that the device could not connect to the network.
  static const int cloudServiceNetworkConnectionFailed = 7;

  /// Error code indicating that the user has revoked permission to use this cloud service.
  static const int cloudServiceRevoked = 8;

  /// Error code indicating that the user has not yet acknowledged Apple’s privacy policy.
  static const int privacyAcknowledgementRequired = 9;

  /// Error code indicating that the app is attempting to use a property for which it does not have the required
  /// entitlement.
  static const int unauthorizedRequestData = 10;

  /// Error code indicating that the offer identifier is invalid.
  static const int invalidOfferIdentifier = 11;

  /// Error code indicating that the signature in a payment discount is not valid.
  static const int invalidSignature = 12;

  /// Error code indicating that parameters are missing in a payment discount.
  static const int missingOfferParams = 13;

  /// Error code indicating that the price you specified in App Store Connect is no longer valid.
  static const int invalidOfferPrice = 14;

  /////////////////////////////
  /// Custom Android codes. ///
  /////////////////////////////

  static const int adaptyNotInitialized = 20;
  static const int productNotFound = 22;

  /// The SDK doesn't return this code to Flutter.
  static const int invalidJson = 23;
  static const int currentSubscriptionToUpdateNotFoundInHistory = 24;

  /// The SDK doesn't return this code to Flutter.
  static const int pendingPurchase = 25;
  static const int billingServiceTimeout = 97;
  static const int featureNotSupported = 98;
  static const int billingServiceDisconnected = 99;
  static const int billingServiceUnavailable = 102;
  static const int billingUnavailable = 103;
  static const int developerError = 105;
  static const int billingError = 106;
  static const int itemAlreadyOwned = 107;
  static const int itemNotOwned = 108;

  /// Android only. A network error while talking to Google Play billing. The SDK may retry the call before it
  /// returns it.
  static const int billingNetworkError = 112;

  //////////////////////////////
  /// Custom StoreKit codes. ///
  //////////////////////////////

  /// No In-App Purchase product identifiers were found.
  static const int noProductIDsFound = 1000;

  /// Unable to fetch available In-App Purchase products at the moment.
  static const int productRequestFailed = 1002;

  /// In-App Purchases are not allowed on this device.
  static const int cantMakePayments = 1003;

  /// No purchases to restore. The SDK doesn't return this code to Flutter: check the access levels of the profile that
  /// `Adapty().restorePurchases()` returns instead.
  static const int noPurchasesToRestore = 1004;

  /// Can't find a valid receipt.
  static const int cantReadReceipt = 1005;

  /// Product purchase failed.
  static const int productPurchaseFailed = 1006;

  /// Receipt refresh operation has been failed.
  static const int refreshReceiptFailed = 1010;

  /// Error occurred in the process of restoring purchases.
  /// The SDK doesn't return this code to Flutter.
  static const int receiveRestoredTransactionsFailed = 1011;

  /// iOS only. On iOS 18 and later, StoreKit couldn't return the subscription status needed to check whether the user
  /// can take a win-back offer of a product of the paywall. `Adapty().getPaywallProducts()` fails with it, and a flow
  /// view reports it to `AdaptyUIFlowsEventsObserver.flowViewDidFailLoadingProducts`.
  static const int fetchSubscriptionStatusFailed = 1020;

  /// iOS only. A transaction had no identifier. The SDK doesn't return this code to Flutter.
  static const int unknownTransactionId = 1030;

  /// iOS only. The payment is deferred, for example while it waits for Ask to Buy approval. The SDK doesn't return
  /// this code to Flutter: `Adapty().makePurchase()` reports such a purchase as `AdaptyPurchaseResultPending`.
  static const int paymentPendingError = 1050;

  /// iOS only. The billing plan of the product can't be bought on this device or in this
  /// storefront.
  static const int billingPlanUnavailable = 1060;

  /////////////////////////////
  /// Custom network codes. ///
  /////////////////////////////

  /// You need to be authenticated to perform requests.
  static const int notActivated = 2002;

  /// Bad request
  static const int badRequest = 2003;

  /// Response code is 429 or 500s.
  static const int serverError = 2004;

  /// Network request failed
  static const int networkFailed = 2005;

  /// We could not decode the response.
  static const int decodingFailed = 2006;

  /// Parameters encoding failed.
  static const int encodingFailed = 2009;
  static const int analyticsDisabled = 3000;

  /// Wrong parameter was passed.
  static const int wrongParam = 3001;

  /// It is not possible to call `.activate` method more than once.
  static const int activateOnceError = 3005;

  /// The user profile was changed during the operation.
  static const int profileWasChanged = 3006;

  static const int unsupportedData = 3007;

  /// `Adapty().logout()` was called while no customer user id is set: the user was never identified or has already
  /// logged out.
  static const int unidentifiedUserLogout = 3020;

  static const int fetchTimeoutError = 3101;

  /// iOS only. Another operation of the same kind, such as showing store messages, is already in
  /// progress.
  static const int operationInProgress = 3201;

  /// iOS only. A required resource was unavailable, such as an active window scene to show store
  /// messages in.
  static const int resolverFailure = 3202;

  /////////////////////////
  /// Custom UI codes. ///
  /////////////////////////

  /// The flow can't be shown here. On iOS, the device's iOS is below 16, which flows require. On
  /// Android, `AdaptyUIFlowPlatformView` is shown in an activity that can't host the flow, such as
  /// the plain `FlutterActivity`; use `FlutterFragmentActivity`. On Android, the widget also
  /// reports it while the app's engine has no activity.
  static const int platformNotSupported = 4001;

  /// iOS only. An onboarding was requested while AdaptyUI was not activated: before
  /// [Adapty.activate] completed, or after activating with `withActivateUI(false)`.
  static const int adaptyNotActivated = 4002;

  /// iOS only. A flow view was requested while AdaptyUI was not activated: before
  /// [Adapty.activate] completed, or after activating with `withActivateUI(false)`.
  static const int adaptyUINotActivated = 4003;

  /// iOS only. AdaptyUI was activated a second time. The SDK doesn't return this code to Flutter: a second
  /// `Adapty().activate()` fails with [activateOnceError] first.
  static const int activateOnce = 4005;

  /// iOS only. The flow has an element of an unexpected type.
  static const int wrongComponentType = 4103;

  /// The flow has an asset of an unexpected type.
  static const int wrongAssetType = 4104;

  /// An exception was thrown from JS during AdaptyUI flow execution.
  static const int jsException = 4105;

  /// A flow script went to a navigator the flow doesn't have.
  static const int navigatorNotFound = 4106;

  /// An open-URL action of the flow has no valid URL.
  static const int invalidActionURL = 4107;

  /// iOS only. An open-URL action asked for the in-app browser with a URL that only the external
  /// browser can open, such as `mailto:`.
  static const int unsupportedURLScheme = 4108;

  /// iOS only. The web view of an onboarding failed.
  static const int webKit = 4200;

  /// iOS only. An embedded view couldn't be created because it got no configuration. The SDK always passes one, so
  /// this code points to an error in the SDK.
  static const int platformView = 4300;

  /// This operation was interrupted by the system.
  static const int operationInterrupted = 9000;

  //////////////////////////////
  /////// Plugin codes. ///////
  //////////////////////////////

  static const int emptyResult = 10001;
  static const int internalPluginError = 10002;
}
