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
  final myName = 'Agaa-${DateTime.now().millisecondsSinceEpoch % 1000}';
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

  // تنبيه: النسخة التجريبية تقبل أي اتصال تلقائياً
  void onInitiated(String id, ConnectionInfo info) {
    Nearby().acceptConnection(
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

  Future<void> sendHello() async {
    final bytes = Uint8List.fromList(utf8.encode('مرحبا من $myName'));
    await Nearby().sendBytesPayload(peerId!, bytes);
    log('أرسلت التحية');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Agaa Talk')),
      body: Column(
        children: [
          const SizedBox(height: 16),
          FilledButton(onPressed: waitForFriend, child: const Text('انتظر')),
          FilledButton(onPressed: searchForFriend, child: const Text('ابحث')),
          FilledButton(
            onPressed: peerId == null ? null : sendHello,
            child: const Text('أرسل مرحبا'),
          ),
          Expanded(
            child: ListView(
              children: [for (final l in logs) ListTile(title: Text(l))],
            ),
          ),
        ],
      ),
    );
  }
}
