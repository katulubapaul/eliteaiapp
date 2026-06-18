import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../theme/app_theme.dart';
import '../../services/database_service.dart';
import 'therapist_details_sheet.dart';

class TherapistsScreen extends StatelessWidget {
  const TherapistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            backgroundColor: AppTheme.background,
            automaticallyImplyLeading: false,
            expandedHeight: 100,
            pinned: true,
            flexibleSpace: FlexibleSpaceBar(
              titlePadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              title: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'Our Therapists',
                    style: TextStyle(
                      color: AppTheme.textLight,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    'Qualified mental health professionals',
                    style: TextStyle(
                      color: AppTheme.secondary,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
            sliver: StreamBuilder<QuerySnapshot>(
              stream: DatabaseService().getVerifiedTherapists(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.only(top: 40),
                      child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                    ),
                  );
                }
                
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.only(top: 60),
                      child: Column(
                        children: [
                          Icon(Icons.people_outline_rounded, color: AppTheme.secondary, size: 48),
                          SizedBox(height: 16),
                          Text(
                            'No verified therapists available at the moment.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppTheme.secondary, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final docs = snapshot.data!.docs;
                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, i) {
                      final data = docs[i].data() as Map<String, dynamic>;
                      final profile = data['profile'] as Map<String, dynamic>;
                      final name = profile['fullName'] ?? 'Therapist';
                      final uid = docs[i].id;
                      
                      return _TherapistCard(
                        uid: uid,
                        profile: profile,
                        data: {
                          'name': name,
                          'specialty': (profile['specialisations'] as List?)?.first ?? 'Mental Health Counselor',
                          'experience': profile['experience'] ?? 'N/A',
                          'available': true,
                          'initials': name.isNotEmpty ? name[0].toUpperCase() : 'T',
                          'color': AppTheme.primary,
                        },
                      );
                    },
                    childCount: docs.length,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TherapistCard extends StatelessWidget {
  final String uid;
  final Map<String, dynamic> profile;
  final Map<String, dynamic> data;

  const _TherapistCard({
    required this.uid,
    required this.profile,
    required this.data,
  });

  @override
  Widget build(BuildContext context) {
    final available = data['available'] as bool;

    return GestureDetector(
      onTap: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => TherapistDetailsSheet(
            therapistUid: uid,
            profile: profile,
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: available
                ? AppTheme.primary.withOpacity(0.2)
                : Colors.transparent,
          ),
        ),
        child: Row(
          children: [
            // Avatar
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: (data['color'] as Color).withOpacity(0.18),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  data['initials'] as String,
                  style: TextStyle(
                    color: data['color'] as Color,
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data['name'] as String,
                    style: const TextStyle(
                      color: AppTheme.textLight,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    data['specialty'] as String,
                    style: const TextStyle(
                      color: AppTheme.secondary,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.work_outline_rounded,
                          color: AppTheme.secondary, size: 13),
                      const SizedBox(width: 3),
                      Text(
                        data['experience'] as String,
                        style: const TextStyle(
                          color: AppTheme.secondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Availability badge
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: available
                    ? AppTheme.primary.withOpacity(0.12)
                    : AppTheme.secondary.withOpacity(0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                available ? 'Available' : 'Busy',
                style: TextStyle(
                  color: available
                      ? AppTheme.primary
                      : AppTheme.secondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
