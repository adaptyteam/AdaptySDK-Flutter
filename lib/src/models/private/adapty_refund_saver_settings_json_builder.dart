part of '../adapty_refund_saver_settings.dart';

extension AdaptyRefundSaverSettingsJSONBuilder on AdaptyRefundSaverSettings {
  static AdaptyRefundSaverSettings fromJsonValue(Map<String, dynamic> json) {
    return AdaptyRefundSaverSettings._(
      json.booleanIfPresent(_Keys.collectingRefundDataConsent),
      json.boolean(_Keys.appDefaultCollectingRefundDataConsent),
      AdaptyRefundPreferenceJSONBuilder.fromJsonValue(json.string(_Keys.refundPreference)),
    );
  }
}

class _Keys {
  static const collectingRefundDataConsent = 'collecting_refund_data_consent';
  static const appDefaultCollectingRefundDataConsent = 'collecting_refund_data_default';
  static const refundPreference = 'refund_preference';
}
