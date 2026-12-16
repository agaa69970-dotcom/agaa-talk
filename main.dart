import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:nearby_connections/nearby_connections.dart';
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(const MaterialApp(home: AgaaTalk()));

class AgaaTalk extends StatefulWidget {
  const AgaaTalk({super.key});
  @override
  State<AgaaTalk> createState() => _AgaaTalkState();
}

class _AgaaTalkState extends State<AgaaTalk> {
  static const serviceId = 'com.agaa.talk';
  final nameBox = TextEditingController();
  final messageBox = TextEditingController();
  String get myName => nameBox.text.trim().isEmpty ? 'Agaa' : nameBox.text.trim();
  final logs = <String>[];
  String? peerId;

  void log(String text) {
    if (mounted) setState(() => logs.insert(0, text));
  }

  Future<void> askPermissions() async {
    await [
      Permission.location,
      Permission.bluetoothAdvertise,
      Permission.bluetoothConnect,
      Permission.bluetoothScan,
      Permission.nearbyWifiDevices,
    ].request();
  }

  // الهاتف الأول: ينتظر
  Future<void> waitForFriend() async {
    try {
      await askPermissions();
      await Nearby().stopAllEndpoints();
      await Nearby().stopAdvertising();
      await Nearby().startAdvertising(
        myName,
        Strategy.P2P_CLUSTER,
        serviceId: serviceId,
        onConnectionInitiated: onInitiated,
        onConnectionResult: onResult,
        onDisconnected: onDisconnected,
      );
      log('أنتظر صديقك... اسمي $myName');
    } catch (e) {
      log('خطأ: $e');
    }
  }

  // الهاتف الثاني: يبحث
  Future<void> searchForFriend() async {
    try {
      await askPermissions();
      await Nearby().stopDiscovery();
      await Nearby().startDiscovery(
        myName,
        Strategy.P2P_CLUSTER,
        serviceId: serviceId,
        onEndpointFound: (id, name, service) async {
          log('وجدت $name');
          try {
            await Nearby().requestConnection(
              myName,
              id,
              onConnectionInitiated: onInitiated,
              onConnectionResult: onResult,
              onDisconnected: onDisconnected,
            );
          } catch (e) {
            log('خطأ: $e');
          }
        },
        onEndpointLost: (id) => log('اختفى الجهاز'),
      );
      log('أبحث...');
    } catch (e) {
      log('خطأ: $e');
    }
  }

  // لا يتم الاتصال إلا بعد تأكيد الرمز في الهاتفين
  Future<void> onInitiated(String id, ConnectionInfo info) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text('اتصال مع ${info.endpointName}'),
        content: Text('تأكد أن الرمز نفسه يظهر في الهاتفين:\n${info.authenticationToken}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('رفض')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('قبول')),
        ],
      ),
    );
    if (ok != true) {
      await Nearby().rejectConnection(id);
      return;
    }
    await Nearby().acceptConnection(
      id,
      onPayLoadRecieved: (from, payload) {
        if (payload.type == PayloadType.BYTES) {
          log('${info.endpointName}: ${utf8.decode(payload.bytes!)}');
        }
      },
      onPayloadTransferUpdate: (from, update) {},
    );
  }

  void onResult(String id, Status status) {
    if (status == Status.CONNECTED) {
      setState(() => peerId = id);
      Nearby().stopDiscovery();
      log('✅ تم الاتصال');
    } else {
      log('فشل الاتصال');
    }
  }

  void onDisconnected(String id) {
    if (mounted) setState(() => peerId = null);
    log('انقطع الاتصال');
  }

  Future<void> sendMessage() async {
    final text = messageBox.text.trim();
    if (text.isEmpty || peerId == null) return;
    try {
      await Nearby().sendBytesPayload(peerId!, Uint8List.fromList(utf8.encode(text)));
      log('أنا: $text');
      messageBox.clear();
    } catch (e) {
      log('خطأ: $e');
    }
  }

  @override
  void dispose() {
    Nearby().stopAllEndpoints();
    nameBox.dispose();
    messageBox.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Agaa Talk')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: nameBox,
              decoration: const InputDecoration(labelText: 'اسمك'),
            ),
          ),
          FilledButton(onPressed: waitForFriend, child: const Text('انتظر')),
          FilledButton(onPressed: searchForFriend, child: const Text('ابحث')),
          Expanded(
            child: ListView(
              children: [for (final l in logs) ListTile(title: Text(l))],
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: messageBox,
                      maxLength: 500,
                      decoration: const InputDecoration(hintText: 'اكتب رسالة', counterText: ''),
                    ),
                  ),
                  IconButton(
                    onPressed: peerId == null ? null : sendMessage,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
