import 'package:socket_io_client/socket_io_client.dart';
import 'package:flutter/foundation.dart';
import 'user_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class WebSocketService {
  static Socket? _socketInstance;

  static Socket get socket => _socketInstance!;
  static final ValueNotifier<bool> isConnected = ValueNotifier(false);
  static Function(dynamic)? _onMessageCallback;

  static String _cleanEnvValue(String? value) {
    if (value == null) return '';
    return value.split('#').first.trim();
  }

  static void connect() {
    if (_socketInstance != null) return; 

    final envServerUrl = _cleanEnvValue(dotenv.env['WS_URL']);
    String serverUrl = envServerUrl.isEmpty ? 'http://10.0.2.2:3000' : envServerUrl;
    _socketInstance = io(serverUrl, OptionBuilder()
        .setTransports(['websocket'])
        .disableAutoConnect()
        .build());

    socket.connect();
    socket.onConnect((_) {
      debugPrint('Connected to server');
      isConnected.value = true;
      socket.emit('register', UserService.userId);
    });
    
    socket.onDisconnect((_) {
      debugPrint('Disconnected from server');
      isConnected.value = false;
    });

    socket.on('private_message', (data) {
      _onMessageCallback?.call(data);
    });

    socket.on('error', (err) {
      debugPrint('Socket error: $err');
    });
  }

  static void setOnMessageCallback(Function(dynamic) callback) {
    _onMessageCallback = callback;
  }

  static void sendMessage(String to, String type, String data, {String? msgId, int? timestamp}) {
    if (socket.connected) {
      socket.emit('private_message', {
        'from': UserService.userId,
        'to': to,
        'type': type,
        'data': data,
        'msgId': msgId,
        'timestamp': timestamp,
      });
    }
  }

  static void disconnect() {
    socket.disconnect();
  }
}
