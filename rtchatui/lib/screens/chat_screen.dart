import 'package:flutter/material.dart';
import 'dart:async';
import '../services/websocket_service.dart';
import '../services/assemblyai_stt.dart';
import '../services/tts_service.dart';
import '../services/offline_stt.dart';
import '../services/platform_support_service.dart';
import '../services/user_service.dart';
import 'package:intl/intl.dart';

class ChatScreen extends StatefulWidget {
  final String? peerId;
  final bool isOffline;
  const ChatScreen({super.key, this.peerId, this.isOffline = false});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen>
    with SingleTickerProviderStateMixin {
  final List<Map<String, dynamic>> _messages = [];
  final Set<String> _messageIds = {};
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final AssemblyAIStreamingSTT _stt = AssemblyAIStreamingSTT();
  final OfflineSTT _offlineSTT = OfflineSTT();

  bool _isSpeaking = false;
  bool _isInitializingOffline = false;
  bool _isOfflineSpeechSupported = true;
  String _partialTranscript = '';
  late AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);

    if (!widget.isOffline) {
      WebSocketService.setOnMessageCallback(_handleIncomingMessage);
      if (!WebSocketService.isConnected.value) {
        WebSocketService.connect();
      }
    } else {
      _loadOfflineSupport();
    }

    _stt.initialize((partial, finalText) {
      if (finalText.isNotEmpty) {
        setState(() {
          _partialTranscript = '';
          _sendTranscript(finalText, 'speech_final');
        });
      } else {
        setState(() {
          _partialTranscript = partial;
        });
        if (!widget.isOffline && partial.isNotEmpty) {
          _sendTranscript(partial, 'speech_partial');
        }
      }
    });
  }

  Future<void> _loadOfflineSupport() async {
    final isSupported = await PlatformSupportService.supportsOfflineSpeech();
    if (!mounted) return;
    setState(() => _isOfflineSpeechSupported = isSupported);
  }

  void _handleIncomingMessage(dynamic data) {
    final String msgId = data['msgId'] ?? '';
    final String type = data['type'];
    final String text = data['data'];
    final String from = data['from'];

    // Deduplication check
    if (_messageIds.contains(msgId)) return;
    if (from == UserService.userId) {
      _messageIds.add(msgId); // Mark as seen even if it's mine
      return;
    }

    if (type == 'speech_partial') {
      setState(() => _partialTranscript = text);
    } else if (type == 'speech_final' || type == 'text') {
      _addMessage(from, text, msgId, false);

      // ONLY speak out loud if it's a typed message from the remote user.
      // If it's speech_final, the remote user already spoke it; reading it via TTS would just be a robotic echo!
      if (type == 'text') {
        TTSService.speak(text);
      }
    }
  }

  void _addMessage(String sender, String text, String msgId, bool isMe) {
    if (_messageIds.contains(msgId)) return;

    setState(() {
      _messageIds.add(msgId);
      _messages.add({
        'sender': sender,
        'text': text,
        'id': msgId,
        'isMe': isMe,
        'time': DateTime.now(),
      });
    });
    _scrollToBottom();
  }

  void _sendTranscript(String text, String type) {
    final msgId = UserService.generateMessageId();
    if (widget.isOffline) {
      if (type == 'speech_final') {
        _addMessage('Spoken', text, msgId, false); // Align left for STT
      }
    } else {
      WebSocketService.socket.emit('private_message', {
        'from': UserService.userId,
        'to': widget.peerId,
        'type': type,
        'data': text,
        'msgId': msgId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      // Only append to the scrollable chat bubbles if it's the final finalized message structure
      if (type == 'speech_final') {
        _addMessage('Me', text, msgId, true);
      }
    }
  }

  void _sendTypedMessage() {
    String text = _textController.text.trim();
    if (text.isEmpty) return;

    final msgId = UserService.generateMessageId();
    if (widget.isOffline) {
      _addMessage('Typed', text, msgId, true); // Align right for Typed
      // Read what I type in offline mode as requested
      TTSService.speak(text);
    } else {
      WebSocketService.socket.emit('private_message', {
        'from': UserService.userId,
        'to': widget.peerId,
        'type': 'text',
        'data': text,
        'msgId': msgId,
        'timestamp': DateTime.now().millisecondsSinceEpoch,
      });
      _addMessage('Me', text, msgId, true);
    }
    _textController.clear();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _startSpeech() async {
    if (widget.isOffline && !_isOfflineSpeechSupported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Offline speech recognition needs Android 11 or newer on this device. Typed messages and text-to-speech still work.',
          ),
        ),
      );
      return;
    }

    if (widget.isOffline && !_isSpeaking) {
      setState(() => _isInitializingOffline = true);
      try {
        await _offlineSTT
            .startListening((text) => _sendTranscript(text, 'speech_final'));
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Offline STT error: $e')));
        }
      } finally {
        if (mounted) setState(() => _isInitializingOffline = false);
      }
    } else {
      await _stt.startRecording();
    }
    setState(() => _isSpeaking = true);
  }

  Future<void> _stopSpeech() async {
    setState(() => _isSpeaking = false);
    if (widget.isOffline) {
      await _offlineSTT.stopListening();
    } else {
      await _stt.stopRecording();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Premium Dark Slate
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                widget.isOffline
                    ? 'Offline Session'
                    : 'Chat with ${widget.peerId}',
                style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Colors.white)),
            if (!widget.isOffline)
              ValueListenableBuilder<bool>(
                valueListenable: WebSocketService.isConnected,
                builder: (ctx, connected, _) => Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color:
                            connected ? Colors.greenAccent : Colors.redAccent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(connected ? 'Online' : 'Offline',
                        style: TextStyle(
                            fontSize: 10,
                            color: Colors.white.withOpacity(0.5))),
                  ],
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
              onPressed: () => setState(() => _messages.clear()),
              icon: const Icon(Icons.delete_outline, color: Colors.white54)),
        ],
      ),
      body: Column(
        children: [
          if (widget.isOffline && !_isOfflineSpeechSupported)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.withOpacity(0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amber.withOpacity(0.35)),
              ),
              child: const Text(
                'Offline voice input is unavailable on this device. Android 11 or newer is required, but you can still type and use text-to-speech.',
                style: TextStyle(
                  color: Colors.white70,
                  height: 1.35,
                  fontSize: 18,
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              itemCount: _messages.length,
              itemBuilder: (ctx, idx) {
                final msg = _messages[_messages.length - 1 - idx];
                return _ChatBubble(
                  text: msg['text'],
                  isMe: msg['isMe'],
                  time: msg['time'],
                  sender: msg['sender'],
                );
              },
            ),
          ),
          if (_partialTranscript.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.teal.withOpacity(0.1),
                border: const Border(
                    top: BorderSide(color: Colors.teal, width: 0.5)),
              ),
              child: Text(
                _partialTranscript,
                style: const TextStyle(
                  color: Colors.tealAccent,
                  fontSize: 24,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          _buildInputArea(),
        ],
      ),
    );
  }

  Widget _buildInputArea() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      decoration: const BoxDecoration(
        color: Color(0xFF1E293B),
        borderRadius: BorderRadius.only(
            topLeft: Radius.circular(20), topRight: Radius.circular(20)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: const Color(0xFF334155),
                borderRadius: BorderRadius.circular(25),
              ),
              child: TextField(
                controller: _textController,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  height: 1.4,
                ),
                decoration: const InputDecoration(
                  hintText: 'Type a message...',
                  hintStyle: TextStyle(color: Colors.white38, fontSize: 18),
                  border: InputBorder.none,
                ),
                onSubmitted: (_) => _sendTypedMessage(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _buildMicButton(),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: _sendTypedMessage,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: const BoxDecoration(
                  color: Colors.blueAccent, shape: BoxShape.circle),
              child: const Icon(Icons.send, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMicButton() {
    final isMicEnabled = !widget.isOffline || _isOfflineSpeechSupported;

    return GestureDetector(
      onTap: isMicEnabled
          ? (_isSpeaking ? _stopSpeech : _startSpeech)
          : _startSpeech,
      child: ScaleTransition(
        scale: _isSpeaking
            ? Tween(begin: 1.0, end: 1.2).animate(_pulseController)
            : const AlwaysStoppedAnimation(1.0),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: !isMicEnabled
                ? Colors.grey
                : (_isSpeaking ? Colors.redAccent : Colors.teal),
            shape: BoxShape.circle,
            boxShadow: _isSpeaking
                ? [
                    BoxShadow(
                        color: Colors.redAccent.withOpacity(0.4),
                        blurRadius: 10,
                        spreadRadius: 2)
                  ]
                : [],
          ),
          child: _isInitializingOffline
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      color: Colors.white, strokeWidth: 2))
              : Icon(_isSpeaking ? Icons.stop : Icons.mic,
                  color: Colors.white, size: 20),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _stt.dispose();
    _offlineSTT.dispose();
    if (!widget.isOffline) {
      WebSocketService.clearOnMessageCallback();
    }
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }
}

class _ChatBubble extends StatelessWidget {
  final String text;
  final bool isMe;
  final DateTime time;
  final String sender;

  const _ChatBubble(
      {required this.text,
      required this.isMe,
      required this.time,
      required this.sender});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.75),
          decoration: BoxDecoration(
            color: isMe
                ? Colors.blueAccent.withOpacity(0.9)
                : const Color(0xFF334155),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(20),
              topRight: const Radius.circular(20),
              bottomLeft: Radius.circular(isMe ? 20 : 0),
              bottomRight: Radius.circular(isMe ? 0 : 20),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isMe)
                Text(sender,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.tealAccent)),
              Text(text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    height: 1.35,
                  )),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(DateFormat('hh:mm a').format(time),
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.5), fontSize: 12)),
                  if (isMe) ...[
                    const SizedBox(width: 4),
                    const Icon(Icons.done_all, size: 12, color: Colors.white54),
                  ]
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
