import 'package:socket_io_client/socket_io_client.dart';
import 'package:flutter/foundation.dart';
import 'user_service.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

class WebSocketService {
  static const String _defaultServerUrl = 'https://rtchat-5ne8.onrender.com';
  static Socket? _socketInstance;

  static Socket get socket => _socketInstance!;
  static final ValueNotifier<bool> isConnected = ValueNotifier(false);
  static Function(dynamic)? _onMessageCallback;
  static Function(dynamic)? _onConnectionRequestCallback;
  static Function(dynamic)? _onConnectionAcceptedCallback;
  static Function(dynamic)? _onConnectionDeclinedCallback;

  static String _cleanEnvValue(String? value) {
    if (value == null) return '';
    return value.split('#').first.trim();
  }

  static String get serverUrl {
    final envServerUrl = _cleanEnvValue(dotenv.env['WS_URL']);
    return envServerUrl.isEmpty ? _defaultServerUrl : envServerUrl;
  }

  static void _attachLifecycleHandlers(Socket socket) {
    socket.onConnect((_) {
      debugPrint('Connected to server: $serverUrl');
      isConnected.value = true;
      socket.emit('register', UserService.userId);
    });

    socket.onDisconnect((reason) {
      debugPrint('Disconnected from server: $reason');
      isConnected.value = false;
    });

    socket.onConnectError((error) {
      debugPrint('Socket connect error: $error');
      isConnected.value = false;
    });

    socket.onError((error) {
      debugPrint('Socket error: $error');
      isConnected.value = false;
    });

    socket.onReconnect((_) {
      debugPrint('Reconnected to server');
      isConnected.value = true;
      socket.emit('register', UserService.userId);
    });

    socket.onReconnectError((error) {
      debugPrint('Socket reconnect error: $error');
      isConnected.value = false;
    });

    socket.onReconnectFailed((_) {
      debugPrint('Socket reconnect failed');
      isConnected.value = false;
    });
  }

  static void _attachMessageHandlers(Socket socket) {
    socket.on('private_message', (data) {
      _onMessageCallback?.call(data);
    });

    socket.on('connection_request', (data) {
      _onConnectionRequestCallback?.call(data);
    });

    socket.on('connection_accepted', (data) {
      _onConnectionAcceptedCallback?.call(data);
    });

    socket.on('connection_declined', (data) {
      _onConnectionDeclinedCallback?.call(data);
    });
  }

  static void connect() {
    if (_socketInstance != null) {
      if (!socket.connected) {
        isConnected.value = false;
        socket.connect();
      } else {
        isConnected.value = true;
      }
      return;
    }

    _socketInstance = io(
      serverUrl,
      OptionBuilder()
          .setTransports(['websocket', 'polling'])
          .enableReconnection()
          .setReconnectionAttempts(10)
          .setReconnectionDelay(1000)
          .setTimeout(20000)
          .disableAutoConnect()
          .build(),
    );

    _attachLifecycleHandlers(socket);
    _attachMessageHandlers(socket);
    isConnected.value = socket.connected;
    socket.connect();
  }

  static void setOnMessageCallback(Function(dynamic) callback) {
    _onMessageCallback = callback;
  }

  static void clearOnMessageCallback() {
    _onMessageCallback = null;
  }

  static void setOnConnectionRequestCallback(Function(dynamic)? callback) {
    _onConnectionRequestCallback = callback;
  }

  static void setOnConnectionAcceptedCallback(Function(dynamic)? callback) {
    _onConnectionAcceptedCallback = callback;
  }

  static void setOnConnectionDeclinedCallback(Function(dynamic)? callback) {
    _onConnectionDeclinedCallback = callback;
  }

  static void sendConnectionRequest(String to) {
    if (socket.connected) {
      socket.emit('connection_request', {
        'from': UserService.userId,
        'to': to,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
    }
  }

  static void respondToConnectionRequest({
    required String requesterId,
    required bool accepted,
  }) {
    if (socket.connected) {
      socket.emit(accepted ? 'connection_accept' : 'connection_decline', {
        'from': UserService.userId,
        'to': requesterId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
    }
  }

  static void sendMessage(String to, String type, String data,
      {String? msgId, int? timestamp}) {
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
    isConnected.value = false;
    _socketInstance?.disconnect();
  }
}
