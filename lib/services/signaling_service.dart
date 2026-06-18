import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class SignalingService {
  static final SignalingService _instance = SignalingService._internal();
  factory SignalingService() => _instance;
  SignalingService._internal();

  // Cloudflare Credentials
  static String get _turnTokenId => dotenv.env['TURN_TOKEN_ID'] ?? '';
  static String get _apiToken => dotenv.env['SIGNALING_API_TOKEN'] ?? '';

  /// Fetches short-lived ICE Server configuration from Cloudflare TURN
  Future<Map<String, dynamic>> getRtcConfiguration() async {
    try {
      final url = Uri.parse('https://rtc.live.cloudflare.com/v1/turn/keys/$_turnTokenId/credentials/generate-ice-servers');
      
      final response = await http.post(
        url,
        headers: {
          'Authorization': 'Bearer $_apiToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'ttl': 86400}), // Credentials valid for 24 hours
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body);
        return {
          'iceServers': data['iceServers'],
        };
      } else {
        throw Exception('Failed to fetch Cloudflare TURN credentials. Status: ${response.statusCode} Body: ${response.body}');
      }
    } catch (e) {
      print('Cloudflare TURN Error: $e');
      // Fallback to standard Google STUN if the request fails
      return {
        'iceServers': [
          {'url': 'stun:stun.l.google.com:19302'},
        ]
      };
    }
  }
}
