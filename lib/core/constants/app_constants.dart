class AppConstants {
  static const String spreadSheetId = '1Vxs3dxvNTxKNyHk-mAm-83X9W1LpF5hYf6ZYdYQdsro';
  static const String driveFolderId = '';
  static const String credentialsFile = 'assets/credentials.json';

  // URL del servidor proxy local que conecta con Google Sheets
  // Emulador Android: 'http://10.0.2.2:8080' (localhost apunta al propio emulador)
  static const String proxyBaseUrl = 'http://localhost:8080';

  // Dólar paralelo (Bs por 1 USD)
  static const double defaultExchangeRate = 12.32;
}