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

  @override
  void initState() {
    super.initState();
    _loadContacts();
    _requestCameraPermission();
  }

  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.request();
    setState(() {
      _hasCameraPermission = status.isGranted;
    });
  }

  void _loadContacts() {
    setState(() {
      _recentContacts = UserService.getContacts();
    });
  }

  void _connectToUser(String peerId) async {
    if (_isConnecting) return;
    if (peerId == UserService.userId) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cannot connect to yourself')));
      return;
    }
    
    setState(() => _isConnecting = true);
    
    await UserService.addContact(peerId);
    if (!WebSocketService.isConnected.value) {
      WebSocketService.connect();
    }
    
    if (mounted) {
      setState(() => _isConnecting = false);
      Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(peerId: peerId)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Connect to User')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _idController,
              decoration: const InputDecoration(labelText: 'Enter User ID', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _connectToUser(_idController.text.trim()),
              child: const Text('Connect'),
            ),
            const SizedBox(height: 24),
            const Text('Scan QR Code', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 8),
            if (_hasCameraPermission)
              SizedBox(
                height: 200,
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
                height: 200,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.grey[800],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text('Camera permission required', style: TextStyle(color: Colors.white54)),
              ),
            const SizedBox(height: 24),
            if (_recentContacts.isNotEmpty)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Recent Contacts', style: TextStyle(fontSize: 16)),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _recentContacts.length,
                        itemBuilder: (ctx, idx) {
                          String contact = _recentContacts[idx];
                          return ListTile(
                            leading: const Icon(Icons.person),
                            title: Text(contact),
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
}