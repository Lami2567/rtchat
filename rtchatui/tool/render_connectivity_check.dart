import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:socket_io_client/socket_io_client.dart';

Future<void> main() async {
  final serverUrl = await _loadServerUrl();
  stdout.writeln('Checking frontend connectivity to $serverUrl');

  await _checkHealth(serverUrl);
  await _checkSocketRegistration(serverUrl);

  stdout.writeln('Render connectivity check passed.');
}

Future<String> _loadServerUrl() async {
  final envFile = File('assets/.env');
  if (!await envFile.exists()) {
    throw Exception('assets/.env was not found');
  }

  final lines = await envFile.readAsLines();
  for (final rawLine in lines) {
    final line = rawLine.split('#').first.trim();
    if (line.startsWith('WS_URL=')) {
      final value = line.substring('WS_URL='.length).trim();
      if (value.isEmpty) {
        throw Exception('WS_URL is empty in assets/.env');
      }
      return value;
    }
  }

  throw Exception('WS_URL was not found in assets/.env');
}

Future<void> _checkHealth(String serverUrl) async {
  final client = HttpClient();
  final uri = Uri.parse(serverUrl).replace(path: '/health');

  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();

    if (response.statusCode != 200 || body.trim() != 'OK') {
      throw Exception(
        'Health check failed: ${response.statusCode} ${body.trim()}',
      );
    }

    stdout.writeln('Health endpoint reachable.');
  } finally {
    client.close(force: true);
  }
}

Future<void> _checkSocketRegistration(String serverUrl) async {
  final registered = Completer<void>();
  final failed = Completer<String>();
  final testUserId =
      'frontend-check-${DateTime.now().millisecondsSinceEpoch}';

  final socket = io(
    serverUrl,
    OptionBuilder()
        .setTransports(['websocket'])
        .enableReconnection()
        .disableAutoConnect()
        .build(),
  );

  socket.onConnect((_) {
    stdout.writeln('Socket connected. Registering test user...');
    socket.emit('register', testUserId);
  });

  socket.on('registered', (_) {
    if (!registered.isCompleted) {
      registered.complete();
    }
  });

  socket.onConnectError((error) {
    if (!failed.isCompleted) {
      failed.complete('connect_error: $error');
    }
  });

  socket.onError((error) {
    if (!failed.isCompleted) {
      failed.complete('socket_error: $error');
    }
  });

  socket.onDisconnect((_) {
    stdout.writeln('Socket disconnected.');
  });

  socket.connect();

  try {
    await Future.any([
      registered.future,
      failed.future.then<void>((message) => throw Exception(message)),
    ]).timeout(const Duration(seconds: 20));
    stdout.writeln('Socket registration succeeded.');
  } finally {
    socket.disconnect();
    socket.dispose();
  }
}
