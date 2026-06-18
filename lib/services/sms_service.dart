import 'dart:convert';
import 'package:http/http.dart' as http;

class SmsService {
  static final SmsService _instance = SmsService._internal();
  factory SmsService() => _instance;
  SmsService._internal();

  // EgoSMS configuration
  static const String _egoSmsUrl = 'https://comms.egosms.co/api/v1/json/';
  static const String _apiUser = 'katulubapaul';
  static const String _apiPassword = '37f045a05d02f6d71089327b69f5ffd7f3176c20e713a20d';

  Future<bool> sendEmergencyAlert({
    required String nokPhoneNumber, 
    required String message
  }) async {
    try {
      // EgoSMS requires numbers in international format (e.g., 2567...)
      final cleanNumber = nokPhoneNumber.replaceAll('+', '').trim();

      // Finalized EgoSMS structure from documentation
      final payload = {
        'method': 'SendSms',
        'userdata': {
          'username': _apiUser,
          'password': _apiPassword,
        },
        'msgdata': [
          {
            'number': cleanNumber,
            'message': message,
            'senderid': 'ELITEAI',
            'priority': '0'
          }
        ]
      };

      final response = await http.post(
        Uri.parse(_egoSmsUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(payload),
      );

      print('EgoSMS Response: ${response.statusCode} - ${response.body}');
      
      // Success response: {"Status":"OK", ...}
      return response.body.contains('"Status":"OK"');
    } catch (e) {
      print('EgoSMS Error: $e');
      return false;
    }
  }
}
