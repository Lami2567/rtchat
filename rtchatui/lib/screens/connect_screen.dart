import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/user_service.dart';
import '../services/websocket_service.dart';
import 'chat_screen.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({super.key});

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final TextEditingController _idController = TextEditingController();
  List<String> _recentContacts = [];
  bool _hasCameraPermission = false;
  bool _isConnecting = false;
  String? _pendingPeerId;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _loadContacts();
    _requestCameraPermission();
    WebSocketService.connect();
    WebSocketService.setOnConnectionAcceptedCallback(_handleConnectionAccepted);
    WebSocketService.setOnConnectionDeclinedCallback(_handleConnectionDeclined);
  }

  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.request();
    if (!mounted) return;
    setState(() {
      _hasCameraPermission = status.isGranted;
    });
  }

  void _loadContacts() {
    setState(() {
      _recentContacts = UserService.getContacts();
    });
  }

  String _extractPeerId(String rawValue) {
    final value = rawValue.trim();
    if (value.isEmpty) return '';

    try {
      final decoded = jsonDecode(value);
      if (decoded is Map<String, dynamic> &&
          decoded['type'] == 'deafcom_connect') {
        return (decoded['userId'] ?? '').toString().trim();
      }
    } catch (_) {
      // Legacy QR values may still contain only the raw user ID.
    }

    return value;
  }

  Future<void> _connectToUser(String peerId) async {
    final normalizedPeerId = _extractPeerId(peerId);

    if (_isConnecting) return;
    if (normalizedPeerId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter or scan a valid user ID')),
      );
      return;
    }
    if (normalizedPeerId == UserService.userId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cannot connect to yourself')),
      );
      return;
    }

    await UserService.addContact(normalizedPeerId);
    WebSocketService.connect();
    WebSocketService.sendConnectionRequest(normalizedPeerId);

    if (!mounted) return;
    setState(() {
      _isConnecting = true;
      _pendingPeerId = normalizedPeerId;
      _statusMessage =
          'Waiting for $normalizedPeerId to accept your chat request...';
    });
  }

  Future<void> _handleConnectionAccepted(dynamic data) async {
    final peerId = (data['from'] ?? '').toString();
    if (!mounted || _pendingPeerId != peerId) return;

    await UserService.addContact(peerId);
    if (!mounted) return;

    setState(() {
      _isConnecting = false;
      _pendingPeerId = null;
      _statusMessage = null;
    });

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ChatScreen(peerId: peerId)),
    );
  }

  void _handleConnectionDeclined(dynamic data) {
    final peerId = (data['from'] ?? '').toString();
    if (!mounted || _pendingPeerId != peerId) return;

    setState(() {
      _isConnecting = false;
      _pendingPeerId = null;
      _statusMessage = '$peerId declined the chat request.';
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$peerId declined your request')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Connect to User')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            if (_statusMessage != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.blueAccent.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(16),
                  border:
                      Border.all(color: Colors.blueAccent.withOpacity(0.35)),
                ),
                child: Text(
                  _statusMessage!,
                  style: const TextStyle(fontSize: 18, height: 1.35),
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _idController,
              style: const TextStyle(fontSize: 20),
              decoration: const InputDecoration(
                labelText: 'Enter User ID',
                labelStyle: TextStyle(fontSize: 18),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed:
                    _isConnecting ? null : () => _connectToUser(_idController.text),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Text(
                    _isConnecting
                        ? 'Waiting for Acceptance...'
                        : 'Send Chat Request',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Scan QR Code',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            if (_hasCameraPermission)
              SizedBox(
                height: 240,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: MobileScanner(
                    onDetect: (capture) {
                      if (_isConnecting) return;
                      final List<Barcode> barcodes = capture.barcodes;
                      if (barcodes.isNotEmpty && barcodes.first.rawValue != null) {
                        _connectToUser(barcodes.first.rawValue!);
                      }
                    },
                  ),
                ),
              )
            else
              Container(
                height: 240,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.grey[800],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Camera permission required',
                  style: TextStyle(color: Colors.white54, fontSize: 18),
                ),
              ),
            const SizedBox(height: 24),
            if (_recentContacts.isNotEmpty)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Recent Contacts',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _recentContacts.length,
                        itemBuilder: (ctx, idx) {
                          final contact = _recentContacts[idx];
                          return ListTile(
                            leading: const Icon(Icons.person),
                            title: Text(
                              contact,
                              style: const TextStyle(fontSize: 18),
                            ),
                            onTap: () => _connectToUser(contact),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    WebSocketService.setOnConnectionAcceptedCallback(null);
    WebSocketService.setOnConnectionDeclinedCallback(null);
    _idController.dispose();
    super.dispose();
  }
}
