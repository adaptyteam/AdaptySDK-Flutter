import 'adapty_log_sink.dart';
import 'adapty_native_transport.dart';
import 'adapty_platform_info.dart';

/// What a runtime takes from the outside world.
final class AdaptyRuntimeEnvironment {
  /// App message ids come from [newMessageId], six random characters from `0-9A-Za-z` when it is null. The token of
  /// the custom localization resolver ids is [resolverToken], eight random characters from `0-9A-Za-z` when it is
  /// null.
  AdaptyRuntimeEnvironment({
    required this.transport,
    required this.platform,
    String Function()? newMessageId,
    String? resolverToken,
  }) : newMessageId = newMessageId ?? _randomMessageId,
       resolverToken = resolverToken ?? randomStamp(8);

  final AdaptyNativeTransport transport;

  final AdaptyPlatformInfo platform;

  /// Makes the id the script receives with an app message.
  final String Function() newMessageId;

  /// Goes into the id of every custom localization resolver this runtime registers, so that a runtime tells its own
  /// ids from those of another runtime or another Flutter engine.
  final String resolverToken;

  static String _randomMessageId() => randomStamp(6);
}
