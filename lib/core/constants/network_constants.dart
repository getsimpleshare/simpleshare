/// Networking constants for UDP discovery and the local HTTP server.
class NetworkConstants {
  const NetworkConstants._();

  static const String multicastGroup = '239.255.42.99';
  static const String broadcastAddress = '255.255.255.255';
  static const int discoveryPort = 45454;
  static const int multicastTtl = 1;

  static const Duration heartbeatInterval = Duration(seconds: 3);
  static const Duration deviceTimeout = Duration(seconds: 15);
  static const Duration pruneInterval = Duration(seconds: 3);

  static const int preferredHttpPort = 45821;
  static const String apiBasePath = '/api/v1';
  static const String healthEndpoint = '$apiBasePath/health';
  static const String deviceEndpoint = '$apiBasePath/device';
  static const String registerEndpoint = '$apiBasePath/register';
  static const String pairEndpoint = '$apiBasePath/pair';
  static const String pairConfirmEndpoint = '$apiBasePath/pair/confirm';
  static const String pairCompleteEndpoint = '$apiBasePath/pair/complete';
  static const String pairDisconnectEndpoint = '$apiBasePath/pair/disconnect';

  static const String transfersBasePath = '$apiBasePath/transfers';
  static const String transfersOfferEndpoint = '$transfersBasePath/offer';

  static const String textBasePath = '$apiBasePath/text';
  static const String textOfferEndpoint = '$textBasePath/offer';

  static const String webApiBasePath = '$apiBasePath/web';
  static const String webSessionEndpoint = '$webApiBasePath/session';
  static const String webSessionConnectEndpoint = '$webSessionEndpoint/connect';
  static const String webSessionDisconnectEndpoint =
      '$webSessionEndpoint/disconnect';
  static const String webTransfersBasePath = '$webApiBasePath/transfers';
  static const String webTransfersOfferEndpoint = '$webTransfersBasePath/offer';
  static const String webEventsEndpoint = '$webApiBasePath/events';

  static const Duration browserSessionTtl = Duration(minutes: 30);
  static const int maxBrowserClients = 5;

  static const Duration qrPairingTtl = Duration(minutes: 3);
  static const Duration pairingApprovalTimeout = Duration(seconds: 60);
  static const Duration confirmWaitTimeout = Duration(seconds: 25);
  static const Duration httpRequestTimeout = Duration(seconds: 6);

  static const Duration transferApprovalTimeout = Duration(minutes: 2);
  static const Duration transferSessionTtl = Duration(hours: 2);
  static const Duration stalePartFileMaxAge = Duration(hours: 6);
  static const int defaultStreamChunkBytes = 524288; // 512 KiB
  static const int defaultWriteBufferBytes = 524288; // 512 KiB
  static const int smallFileInlineVerifyThresholdBytes = 524288; // 512 KiB
  static const int progressUiThrottleMs = 100;
  static const int maxConcurrentFilesPerTransfer = 4;
  static const int maxConcurrentIncomingTransfers = 3;
}
