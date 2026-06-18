import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/database_service.dart';
import '../../services/sms_service.dart';

class CrisisSupportScreen extends StatefulWidget {
  const CrisisSupportScreen({super.key});

  @override
  State<CrisisSupportScreen> createState() => _CrisisSupportScreenState();
}

class _CrisisSupportScreenState extends State<CrisisSupportScreen> {
  bool _isSendingSos = false;

  final List<Map<String, String>> _resources = [
    {
      'name': 'Mental Health Uganda',
      'number': '0800212121',
      'desc': 'Toll-free confidential psychological support.',
      'type': 'Toll-Free'
    },
    {
      'name': 'Heart to Heart Spaces',
      'number': '0751703440',
      'desc': 'Counseling and mental health awareness.',
      'type': 'WhatsApp/Call'
    },
    {
      'name': 'ActionAid (GBV)',
      'number': '0800333000',
      'desc': '24/7 Support for Gender-Based Violence.',
      'type': 'Toll-Free'
    },
    {
      'name': 'Safe Places Uganda',
      'number': '0414672684',
      'desc': 'Professional psychiatric and counseling services.',
      'type': 'Office'
    },
    {
      'name': 'Uganda Police',
      'number': '999',
      'desc': 'National emergency response.',
      'type': 'Emergency'
    },
    {
      'name': 'Uganda Police (Alt)',
      'number': '112',
      'desc': 'Alternative emergency number.',
      'type': 'Emergency'
    },
  ];

  Future<void> _makeCall(String number) async {
    final Uri url = Uri.parse('tel:$number');
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not launch phone app')),
        );
      }
    }
  }

  Future<void> _triggerSos() async {
    final uid = AuthService().currentUid;
    if (uid == null) return;

    setState(() => _isSendingSos = true);

    try {
      // 1. Fetch user name for the message
      final userSnap = await DatabaseService().getUserProfile(uid);
      final userData = userSnap.data() as Map<String, dynamic>?;
      String patientName = 'A user';
      if (userData != null) {
        final profile = userData['profile'] as Map<String, dynamic>?;
        patientName = profile?['name'] ?? profile?['fullName'] ?? 'A user';
      }

      // 2. Fetch Next of Kin
      final nokList = await DatabaseService().getNextOfKin(uid);

      if (nokList.isEmpty) {
        // No NOK -> Call Police
        await _makeCall('999');
      } else {
        // Send SMS to all NOKs
        int successCount = 0;
        for (var nok in nokList) {
          final phone = nok['phone'] as String?;
          final name = nok['fullName'] as String? ?? 'Contact';
          final languages = nok['languages'] as List<dynamic>? ?? ['English'];
          
          if (phone != null && phone.isNotEmpty) {
            final message = _getTranslatedSosMessage(
              language: languages.isNotEmpty ? languages.first.toString() : 'English',
              nokName: name,
              patientName: patientName,
            );
            
            final success = await SmsService().sendEmergencyAlert(
              nokPhoneNumber: phone,
              message: message,
            );
            if (success) successCount++;
          }
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('SOS alerts sent to $successCount contact(s)'),
              backgroundColor: AppTheme.primary,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('SOS Error: $e'), backgroundColor: AppTheme.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingSos = false);
    }
  }

  String _getTranslatedSosMessage({
    required String language,
    required String nokName,
    required String patientName,
  }) {
    switch (language) {
      case 'Luganda':
        return 'OKULABULA OKW’AMAGWIRA: Kano kakubiriza okuva eri ELITE AI ku lwa $patientName. $nokName, mugende mumulabeko mangu ddala.';
      case 'Runyankole':
        return 'OKURABURA KW\'AHIGURU: Eki n\'ekirabura kuruga ELITE AI ahabwa $patientName. $nokName, mureebe ahariwe mangu muno.';
      case 'Lusoga':
        return 'OKULABULA OKW’AMAGWIRA: Kano kakubiriza okuva eri ELITE AI ku lwa $patientName. $nokName, mugende mumulabeko mangu.';
      case 'Lumasaba':
        return 'KUBALAMUSA OKW’AMAGWIRA: Kano kakubiriza khuruga khu ELITE AI khulwa $patientName. $nokName, muche mumulabeko mangu.';
      case 'Ateso':
        return 'AIYARE NA APOLON: Enge kanyenut ELITE AI kanu $patientName. $nokName, kanyenut ngesi atipei.';
      default:
        return 'URGENT: This is an emergency alert from ELITE AI for $patientName. $nokName, please check on them immediately.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('Crisis Support', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
        iconTheme: const IconThemeData(color: AppTheme.textLight),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'You are not alone.',
              style: TextStyle(color: AppTheme.textLight, fontSize: 28, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'If you are in immediate danger or need someone to talk to, use the resources below.',
              style: TextStyle(color: AppTheme.secondary, fontSize: 16),
            ),
            const SizedBox(height: 32),
            
            // SOS Button
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppTheme.error.withOpacity(0.1),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppTheme.error.withOpacity(0.3), width: 2),
              ),
              child: Column(
                children: [
                  const Text(
                    'Emergency SOS',
                    style: TextStyle(color: AppTheme.error, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Clicking this will alert all your Recovery Contacts via SMS. If no contacts are set, it will call the Police.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.secondary, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: 140,
                    height: 140,
                    child: ElevatedButton(
                      onPressed: _isSendingSos ? null : _triggerSos,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.error,
                        shape: const CircleBorder(),
                        elevation: 8,
                        shadowColor: AppTheme.error.withOpacity(0.5),
                      ),
                      child: _isSendingSos
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.warning_amber_rounded, size: 40, color: Colors.white),
                                SizedBox(height: 8),
                                Text('SOS', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
            
            const SizedBox(height: 40),
            const Text(
              'Professional Help',
              style: TextStyle(color: AppTheme.textLight, fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _resources.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final res = _resources[index];
                return InkWell(
                  onTap: () => _makeCall(res['number']!),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.primary.withOpacity(0.1)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.primary.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.phone_in_talk_rounded, color: AppTheme.primary, size: 24),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(res['name']!, 
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold, fontSize: 16)
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppTheme.primary.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(res['type']!, style: const TextStyle(color: AppTheme.primary, fontSize: 10, fontWeight: FontWeight.bold)),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(res['desc']!, style: const TextStyle(color: AppTheme.secondary, fontSize: 12)),
                              const SizedBox(height: 4),
                              Text(res['number']!, style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600, fontSize: 14)),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right, color: AppTheme.secondary),
                      ],
                    ),
                  ),
                );
              },
            ),
            
            const SizedBox(height: 40),
            Center(
              child: Text(
                'Stay safe. You are valued.',
                style: TextStyle(color: AppTheme.secondary.withOpacity(0.5), fontStyle: FontStyle.italic),
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}
