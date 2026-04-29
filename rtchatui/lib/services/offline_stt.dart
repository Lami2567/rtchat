import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:vosk_flutter_2/vosk_flutter_2.dart';
import 'package:permission_handler/permission_handler.dart';

class OfflineSTT {
  final VoskFlutterPlugin _vosk = VoskFlutterPlugin.instance();
  Model? _model;
  Recognizer? _recognizer;
  SpeechService? _speechService;
  StreamSubscription? _resultSubscription;
  bool _isListening = false;
  Function(String)? _onResult;

  static const int _sampleRate = 16000;

  Future<void> _initModel() async {
    if (_model != null) return;
    
    // Check permissions
    var status = await Permission.microphone.status;
    if (!status.isGranted) {
      status = await Permission.microphone.request();
      if (!status.isGranted) {
        throw Exception('Microphone permission not granted');
      }
    }
    
    debugPrint('Initializing Vosk model from assets/models/vosk.zip...');
    try {
      final modelPath = await ModelLoader().loadFromAssets('assets/models/vosk.zip');
      debugPrint('Model extracted to: $modelPath');

      // Verify directory structure before creating model
      final dir = Directory(modelPath);
      if (!await dir.exists()) {
        throw Exception('Model directory does not exist after extraction: $modelPath');
      }
      
      final subDirs = dir.listSync();
      debugPrint('Contents of model directory: ${subDirs.map((e) => e.path).toList()}');

      _model = await _vosk.createModel(modelPath);
      _recognizer = await _vosk.createRecognizer(model: _model!, sampleRate: _sampleRate);
      debugPrint('Vosk model initialized successfully');
    } catch (e) {
      debugPrint('Vosk initialization Error: $e');
      rethrow;
    }
  }

  Future<void> startListening(Function(String) onResult) async {
    if (_isListening) return;
    _onResult = onResult;

    try {
      await _initModel();
      
      if (_speechService == null) {
        _speechService = await _vosk.initSpeechService(_recognizer!);
      }

      _isListening = true;

      await _resultSubscription?.cancel();
      _resultSubscription = _speechService?.onResult().listen((jsonString) {
        if (!_isListening) return;
        try {
          final Map<String, dynamic> data = json.decode(jsonString);
          final String text = data['text'] ?? '';
          if (text.isNotEmpty) {
            _onResult?.call(text);
          }
        } catch (e) {
          debugPrint('Error parsing Vosk result: $e');
        }
      });

      await _speechService?.start();
      debugPrint('Offline STT record started');

    } catch (e) {
      debugPrint('Start Offline STT Exception: $e');
      _isListening = false;
      stopListening();
      rethrow;
    }
  }

  Future<void> stopListening() async {
    _isListening = false;
    try {
      await _speechService?.stop();
    } catch (e) {
      debugPrint('Stop Offline STT Error: $e');
    }
  }

  void dispose() {
    stopListening();
    _resultSubscription?.cancel();
    _speechService?.dispose();
    _recognizer?.dispose();
    _model?.dispose();
  }
}