import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:web_socket_channel/io.dart';
import 'package:record/record.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

typedef TranscriptCallback = void Function(String partial, String finalText);

class AssemblyAIStreamingSTT {
  static const String _assemblyBaseUrl = 'wss://streaming.assemblyai.com/v3/ws';
  IOWebSocketChannel? _channel;
  final AudioRecorder _recorder = AudioRecorder();
  bool _isRecording = false;
  TranscriptCallback? _onTranscript;
  StreamSubscription? _channelSubscription;
  StreamSubscription? _recorderSubscription;

  void initialize(TranscriptCallback callback) {
    _onTranscript = callback;
  }

  String _cleanEnvValue(String? value) {
    if (value == null) return '';
    return value.split('#').first.trim();
  }

  Uri _backendUri(String path, [Map<String, String>? queryParameters]) {
    final rawBaseUrl = _cleanEnvValue(dotenv.env['WS_URL']);
    final baseUri = Uri.parse(
      rawBaseUrl.isEmpty ? 'http://10.0.2.2:3000' : rawBaseUrl,
    );
    return baseUri.replace(
      path: path,
      queryParameters: queryParameters,
    );
  }

  Future<String> _fetchTemporaryToken() async {
    final uri = _backendUri('/assemblyai/token', {'expires_in_seconds': '300'});
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Token request failed (${response.statusCode}): $body');
      }

      final Map<String, dynamic> payload = jsonDecode(body);
      final token = payload['token']?.toString() ?? '';
      if (token.isEmpty) {
        throw Exception('Backend returned an empty AssemblyAI token');
      }
      return token;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> startRecording() async {
    if (_isRecording) return;
    
    final hasPermission = await _recorder.hasPermission();
    if (!hasPermission) {
      debugPrint('[AssemblyAI] Microphone permission denied');
      return;
    }

    try {
      debugPrint('[AssemblyAI] Requesting temporary token from backend...');
      final token = await _fetchTemporaryToken();
      final wsUrl = Uri.parse(_assemblyBaseUrl).replace(queryParameters: {
        'sample_rate': '16000',
        'speech_model': 'u3-rt-pro',
        'format_turns': 'true',
        'token': token,
      }).toString();

      debugPrint('[AssemblyAI] Opening streaming WebSocket...');
      final ws = await WebSocket.connect(wsUrl);
      
      _channel = IOWebSocketChannel(ws);
      debugPrint('[AssemblyAI] WebSocket connection established to streaming v3.');
      
      await _channelSubscription?.cancel();
      _channelSubscription = _channel!.stream.listen(
        (message) => _handleMessage(message),
        onError: (error) => debugPrint('[AssemblyAI] Stream Error: $error'),
        onDone: () => debugPrint('[AssemblyAI] Stream Connection Closed'),
      );
      
      _isRecording = true;

      debugPrint('[AssemblyAI] Starting microphone 16-bit 16kHz PCM stream capture...');
      final recordStream = await _recorder.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: 16000,
        numChannels: 1,
      ));

      await _recorderSubscription?.cancel();
      _recorderSubscription = recordStream.listen((Uint8List chunk) {
        if (!_isRecording || _channel == null) return;
        _channel?.sink.add(chunk);
      }, onError: (e) {
        debugPrint('[AssemblyAI] Microphone Capture Stream Error: $e');
        stopRecording();
      });

    } catch (e) {
      debugPrint('[AssemblyAI] Start Recording Exception Fired: $e');
      _isRecording = false;
      stopRecording();
    }
  }

  void _handleMessage(dynamic message) {
    try {
      final Map<String, dynamic> data = jsonDecode(message);
      
      if (data['type'] == 'Turn') {
        final transcript = (data['transcript'] ?? '').toString().trim();
        if (transcript.isEmpty) return;

        final isFinal = data['end_of_turn'] == true;
        if (isFinal) {
          debugPrint('[AssemblyAI] Received Final: $transcript');
          _onTranscript?.call('', transcript);
        } else {
          debugPrint('[AssemblyAI] Received Partial: $transcript');
          _onTranscript?.call(transcript, '');
        }
      } else if (data['type'] == 'Begin') {
        debugPrint('[AssemblyAI] Protocol Log: Begin -> ID: ${data['id']}');
      } else if (data['error'] != null) {
        debugPrint('[AssemblyAI] API Remote Error: ${data['error']}');
      }
    } catch (e) {
      debugPrint('[AssemblyAI] Error decoding incoming message bytes: $e');
    }
  }

  Future<void> stopRecording() async {
    _isRecording = false;
    debugPrint('[AssemblyAI] Halting recording sequence...');
    try {
      await _recorder.stop();
      if (_channel != null) {
        _channel!.sink.add(jsonEncode({"type": "Terminate"}));
        await Future.delayed(const Duration(milliseconds: 300));
        _channel!.sink.close();
        _channel = null;
      }
      await _channelSubscription?.cancel();
      await _recorderSubscription?.cancel();
      debugPrint('[AssemblyAI] Cleanup completed successfully.');
    } catch (e) {
      debugPrint('[AssemblyAI] Stop Recording Error constraint triggered: $e');
    }
  }

  void dispose() {
    stopRecording();
    _channelSubscription?.cancel();
    _recorderSubscription?.cancel();
    _recorder.dispose();
  }
}
