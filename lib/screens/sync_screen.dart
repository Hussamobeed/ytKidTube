import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';
import '../services/sync_service.dart';
import '../utils/constants.dart';

/// Sync the library with the parent's other devices on the same Wi-Fi.
///
/// On one device: turn on sharing and read the 6-digit code.
/// On the other: find the device (or type its IP), enter the code,
/// and both libraries merge — videos, Shorts, channels, and removals.
class SyncScreen extends StatefulWidget {
  const SyncScreen({super.key});

  @override
  State<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends State<SyncScreen> {
  SyncServer? _server;
  String? _code;
  String? _myIp;
  String _shareStatus = '';
  bool _searching = false;
  bool _syncing = false;
  List<SyncDevice> _devices = [];
  String _result = '';
  final _ipController = TextEditingController();
  final _codeController = TextEditingController();
  final _nameController = TextEditingController(text: 'My phone');

  @override
  void dispose() {
    _server?.stop();
    _ipController.dispose();
    _codeController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _toggleSharing(bool on) async {
    if (!on) {
      await _server?.stop();
      setState(() {
        _server = null;
        _code = null;
        _shareStatus = '';
      });
      return;
    }
    final provider = Provider.of<AppProvider>(context, listen: false);
    final code = generateSyncCode();
    final server = SyncServer(
      code: code,
      deviceName: _nameController.text.trim().isEmpty
          ? 'KidTube device'
          : _nameController.text.trim(),
      exportLibrary: provider.exportLibrary,
      importLibrary: provider.importLibrary,
      onStatus: (status) {
        if (mounted) setState(() => _shareStatus = status);
      },
    );
    try {
      await server.start();
      final ip = await localIpAddress();
      setState(() {
        _server = server;
        _code = code;
        _myIp = ip;
        _shareStatus = 'Waiting for the other device…';
      });
    } catch (e) {
      setState(() => _shareStatus =
          'Could not start sharing. Is another sync already running?');
    }
  }

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _result = '';
    });
    final devices = await discoverDevices();
    if (!mounted) return;
    setState(() {
      _devices = devices;
      _searching = false;
      if (devices.isEmpty) {
        _result = 'No sharing device found. Turn on sharing on the '
            'other device (same Wi-Fi), or type its IP address below.';
      }
    });
  }

  Future<void> _sync(String ip, int port) async {
    final code = _codeController.text.trim();
    if (code.length != 6) {
      setState(() => _result =
          'Enter the 6-digit code shown on the other device first.');
      return;
    }
    final provider = Provider.of<AppProvider>(context, listen: false);
    setState(() {
      _syncing = true;
      _result = 'Syncing…';
    });
    try {
      final summary = await syncWithDevice(
        ip: ip,
        port: port,
        code: code,
        exportLibrary: provider.exportLibrary,
        importLibrary: provider.importLibrary,
      );
      if (!mounted) return;
      setState(() => _result = 'Synced ✓ $summary');
    } on SyncException catch (e) {
      if (!mounted) return;
      setState(() => _result = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _result = 'Sync failed: $e');
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: AppColors.ytGrey),
        filled: true,
        fillColor: AppColors.ytDarkBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide.none,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final sharing = _server != null;
    return Scaffold(
      backgroundColor: AppColors.ytDarkBg,
      appBar: AppBar(
        backgroundColor: AppColors.ytDarkBg,
        title: const Text('Sync with my devices',
            style: TextStyle(color: AppColors.white)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Both devices must be on the same Wi-Fi. Sync merges the '
              'libraries both ways: videos, Shorts, channels, and '
              'removals. Nothing leaves your home network.',
              style: TextStyle(color: AppColors.ytGrey, fontSize: 13),
            ),
            const SizedBox(height: 24),
            const Text('1) On this device — share',
                style: TextStyle(
                    color: AppColors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              enabled: !sharing,
              style: const TextStyle(color: AppColors.white),
              decoration: _fieldDecoration('This device name, e.g. My phone'),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Share this library',
                  style: TextStyle(color: AppColors.white)),
              value: sharing,
              activeThumbColor: AppColors.ytRed,
              onChanged: _toggleSharing,
            ),
            if (sharing) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.ytDarkSurface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    const Text('Code for the other device',
                        style: TextStyle(color: AppColors.ytGrey)),
                    Text(
                      _code ?? '',
                      style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 40,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 8),
                    ),
                    if (_myIp != null)
                      Text('This device IP: $_myIp',
                          style: const TextStyle(
                              color: AppColors.ytGrey, fontSize: 12)),
                    const SizedBox(height: 8),
                    Text(_shareStatus,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: AppColors.white, fontSize: 13)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 32),
            const Text('2) Or sync from another device',
                style: TextStyle(
                    color: AppColors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            TextField(
              controller: _codeController,
              keyboardType: TextInputType.number,
              maxLength: 6,
              style: const TextStyle(
                  color: AppColors.white, fontSize: 20, letterSpacing: 6),
              decoration: _fieldDecoration('6-digit code from other device'),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: _searching || _syncing ? null : _search,
              icon: _searching
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.wifi_find, color: Colors.white),
              label: Text(
                  _searching ? 'Searching…' : 'Find sharing devices',
                  style: const TextStyle(color: Colors.white)),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.ytRed),
            ),
            for (final device in _devices)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.phone_android,
                    color: AppColors.white),
                title: Text(device.name,
                    style: const TextStyle(color: AppColors.white)),
                subtitle: Text(device.ip,
                    style: const TextStyle(color: AppColors.ytGrey)),
                trailing: ElevatedButton(
                  onPressed:
                      _syncing ? null : () => _sync(device.ip, device.port),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.ytRed),
                  child: const Text('Sync',
                      style: TextStyle(color: Colors.white)),
                ),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ipController,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: AppColors.white),
                    decoration:
                        _fieldDecoration('Or type its IP, e.g. 192.168.1.5'),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _syncing
                      ? null
                      : () => _sync(_ipController.text.trim(), syncPort),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.ytRed),
                  child: const Text('Sync',
                      style: TextStyle(color: Colors.white)),
                ),
              ],
            ),
            if (_result.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(_result,
                  style: const TextStyle(
                      color: AppColors.white, fontSize: 14)),
            ],
          ],
        ),
      ),
    );
  }
}
