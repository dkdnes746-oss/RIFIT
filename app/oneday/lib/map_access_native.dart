import 'package:flutter/services.dart';

const _channel = MethodChannel('com.rifit.oneday/maps');

Future<bool> loadOnedayMap(VoidCallback onAuthFailure) async {
  try {
    return await _channel.invokeMethod<bool>('isConfigured') ?? false;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}
