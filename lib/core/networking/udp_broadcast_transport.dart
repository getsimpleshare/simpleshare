import 'dart:async';
import 'dart:io';

import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/networking/discovery_transport.dart';
import 'package:simpleshare/core/utils/app_logger.dart';

/// UDP broadcast fallback transport.
///
/// Sends `HELLO` announcements to the limited broadcast address (`255.255.255.255`)
/// on networks or mobile hotspots that filter IP multicast (`239.255.42.99`).
/// Incoming broadcast packets are received on port 45454 alongside multicast.
class UdpBroadcastTransport implements DiscoveryTransport {
  UdpBroadcastTransport({
    int targetPort = NetworkConstants.discoveryPort,
    String broadcastAddress = NetworkConstants.broadcastAddress,
  }) : _targetPort = targetPort,
       _broadcastAddress = InternetAddress(broadcastAddress);

  final int _targetPort;
  final InternetAddress _broadcastAddress;
  final AppLogger _logger = const AppLogger('UdpBroadcastTransport');

  final StreamController<IncomingDiscoveryDatagram> _emptyIncoming =
      StreamController<IncomingDiscoveryDatagram>.broadcast();

  RawDatagramSocket? _socket;
  bool _isActive = false;

  @override
  Stream<IncomingDiscoveryDatagram> get incomingDatagrams =>
      _emptyIncoming.stream;

  @override
  bool get isActive => _isActive;

  @override
  Future<void> start() async {
    if (_isActive) return;
    final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket.broadcastEnabled = true;
    _socket = socket;
    _isActive = true;
    _logger.info(
      'Broadcast fallback ready for ${_broadcastAddress.address}:$_targetPort',
    );
  }

  @override
  Future<void> sendAnnouncement(List<int> payload) async {
    final socket = _socket;
    if (socket == null || !_isActive) return;

    try {
      socket.send(payload, _broadcastAddress, _targetPort);
    } on SocketException catch (error) {
      _logger.warning('Broadcast HELLO failed', error);
    } on OSError catch (error) {
      _logger.warning('OS error sending broadcast HELLO', error);
    }
  }

  @override
  Future<void> stop() async {
    _isActive = false;
    try {
      _socket?.close();
    } catch (_) {
      // Ignore close errors during shutdown.
    }
    _socket = null;
  }

  Future<void> dispose() async {
    await stop();
    if (!_emptyIncoming.isClosed) {
      await _emptyIncoming.close();
    }
  }
}
