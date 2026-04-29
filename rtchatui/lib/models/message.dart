class ChatMessage {
  final String from;
  final String type; // 'speech_partial', 'speech_final', 'text'
  final String data;
  final DateTime timestamp;

  ChatMessage({required this.from, required this.type, required this.data, required this.timestamp});

  Map<String, dynamic> toJson() => {'from': from, 'type': type, 'data': data, 'timestamp': timestamp.toIso8601String()};
}