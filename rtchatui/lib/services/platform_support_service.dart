import 'dart:io';

import 'package:flutter/services.dart';

class PlatformSupportService {
  static const int offlineSpeechMinAndroidSdk = 30;
  static const MethodChannel _channel = MethodChannel(
    'com.example.rtchatui/platform',
  );

  static Future<int?> getAndroidSdkInt() async {
    if (!Platform.isAndroid) return null;
    return _channel.invokeMethod<int>('getAndroidSdkInt');
  }

  static Future<bool> supportsOfflineSpeech() async {
    final sdkInt = await getAndroidSdkInt();
    if (sdkInt == null) return true;
    return sdkInt >= offlineSpeechMinAndroidSdk;
  }
}
