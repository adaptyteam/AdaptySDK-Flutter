part of '../adapty_refund_preference.dart';

extension AdaptyRefundPreferenceJSONBuilder on AdaptyRefundPreference {
  dynamic get jsonValue => value;

  static AdaptyRefundPreference fromJsonValue(String json) => AdaptyRefundPreference(json);
}
