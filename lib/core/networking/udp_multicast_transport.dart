import 'dart:async';
import 'dart:io';

import 'package:simpleshare/core/constants/network_constants.dart';
import 'package:simpleshare/core/networking/discovery_transport.dart';
import 'package:simpleshare/core/networking/network_interface_service.dart';
import 'package:simpleshare/core/platform/platform_info.dart';
import 'package:simpleshare/core/utils/app_logger.dart';
import 'package:simpleshare/shared/models/discovered_device.dart';

/// UDP multicast implementation of [DiscoveryTransport] using `dart:io`.
class UdpMulticastTransport implements DiscoveryTransport {
  UdpMulticastTransport({
    required NetworkInterfaceService interfaceService,
    PlatformInfo platformInfo = const DartPlatformInfo(),
    String multicastAddress = NetworkConstants.multicastGroup,
    int port = NetworkConstants.discoveryPort,
    int multicastTtl = NetworkConstants.multicastTtl,
  }) : _interfaceService = interfaceService,
       _platformInfo = platformInfo,
       _multicastAddress = InternetAddress(multicastAddress),
       _port = port,
       _multicastTtl = multicastTtl;

  final NetworkInterfaceService _interfaceService;
  final PlatformInfo _platformInfo;
  final InternetAddress _multicastAddress;
  final int _port;
  final int _multicastTtl;
  final AppLogger _logger = const AppLogger('UdpMulticastTransport');

  final StreamController<IncomingDiscoveryDatagram> _datagramController =
      StreamController<IncomingDiscoveryDatagram>.broadcast();

  RawDatagramSocket? _socket;
  StreamSubscription<RawSocketEvent>? _subscription;
  bool _isActive = false;

  @override
  Stream<IncomingDiscoveryDatagram> get incomingDatagrams =>
      _datagramController.stream;

  @override
  bool get isActive => _isActive;

  @override
  Future<void> start() async {
    if (_isActive) return;

    final socket = await _bindSocket();
    _socket = socket;
    socket.multicastHops = _multicastTtl;
    socket.multicastLoopback = true;

    await _joinMulticastGroups(socket);

    _subscription = socket.listen(
      (event) {
        if (event != RawSocketEvent.read) return;
        while (true) {
          final datagram = socket.receive();
          if (datagram == null) break;
          if (!_datagramController.isClosed) {
            _datagramController.add(
              IncomingDiscoveryDatagram(
                data: datagram.data,
                sourceAddress: datagram.address,
                source: DiscoverySource.multicast,
              ),
            );
          }
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        _logger.warning('UDP socket stream error', error);
      },
      cancelOnError: false,
    );

    _isActive = true;
    _logger.info(
      'Joined multicast ${_multicastAddress.address}:$_port (TTL $_multicastTtl)',
    );
  }

  Future<RawDatagramSocket> _bindSocket() async {
    try {
      return await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        _port,
        reuseAddress: true,
        reusePort: _platformInfo.supportsReusePort,
        ttl: _multicastTtl,
      );
    } on SocketException catch (error) {
      if (_platformInfo.supportsReusePort) {
        _logger.warning('Retrying UDP bind without reusePort', error);
        return RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          _port,
          reuseAddress: true,
          reusePort: false,
          ttl: _multicastTtl,
        );
      }
      rethrow;
    }
  }

  Future<void> _joinMulticastGroups(RawDatagramSocket socket) async {
    var joinedAny = false;
    try {
      final rawInterfaces = await NetworkInterface.list(
        includeLoopback: false,
        includeLinkLocal: false,
        type: InternetAddressType.IPv4,
      );
      final usable = _interfaceService.extractUsableInterfaces(rawInterfaces);
      final usableNames = usable.map((info) => info.name).toSet();

      for (final iface in rawInterfaces) {
        if (!usableNames.contains(iface.name)) continue;
        try {
          socket.joinMulticast(_multicastAddress, iface);
          joinedAny = true;
        } on SocketException catch (error) {
          _logger.warning(
            'Could not join multicast on interface ${iface.name}',
            error,
          );
        } on OSError catch (error) {
          _logger.warning(
            'OS error joining multicast on interface ${iface.name}',
            error,
          );
        }
      }
    } on SocketException catch (error) {
      _logger.warning(
        'Interface enumeration failed during multicast join',
        error,
      );
    }

    if (!joinedAny) {
      try {
        socket.joinMulticast(_multicastAddress);
      } catch (error) {
        _logger.warning('Default multicast group join failed', error);
      }
    }
  }

  @override
  Future<void> sendAnnouncement(List<int> payload) async {
    final socket = _socket;
    if (socket == null || !_isActive) return;

    try {
      socket.send(payload, _multicastAddress, _port);
    } on SocketException catch (error) {
      _logger.warning('Failed to send multicast HELLO', error);
    } on OSError catch (error) {
      _logger.warning('OS error sending multicast HELLO', error);
    }
  }

  @override
  Future<void> stop() async {
    _isActive = false;
    await _subscription?.cancel();
    _subscription = null;
    try {
      _socket?.close();
    } catch (_) {
      // Ignore close errors during shutdown.
    }
    _socket = null;
  }

  Future<void> dispose() async {
    await stop();
    if (!_datagramController.isClosed) {
      await _datagramController.close();
    }
  }
}
