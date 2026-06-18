import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../theme/app_theme.dart';
import '../../services/database_service.dart';
import '../../services/auth_service.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  String _filter = 'All'; // All, Pending, Verified, Suspended

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: Row(
        children: [
          // ── Sidebar ────────────────────────────────────────────────────────
          _buildSidebar(),
          
          // ── Main Content ────────────────────────────────────────────────────
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                Expanded(child: _buildTherapistList()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar() {
    return Container(
      width: 260,
      color: AppTheme.surface,
      child: Column(
        children: [
          const SizedBox(height: 40),
          const Icon(Icons.spa_outlined, color: AppTheme.primary, size: 48),
          const SizedBox(height: 12),
          const Text('ELITE AI ADMIN', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold, letterSpacing: 2)),
          const SizedBox(height: 40),
          _SidebarItem(icon: Icons.dashboard_outlined, label: 'All Therapists', selected: _filter == 'All', onTap: () => setState(() => _filter = 'All')),
          _SidebarItem(icon: Icons.pending_actions_rounded, label: 'Pending Approvals', selected: _filter == 'Pending', onTap: () => setState(() => _filter = 'Pending')),
          _SidebarItem(icon: Icons.verified_user_outlined, label: 'Verified Experts', selected: _filter == 'Verified', onTap: () => setState(() => _filter = 'Verified')),
          _SidebarItem(icon: Icons.block_flipped, label: 'Suspended Accounts', selected: _filter == 'Suspended', onTap: () => setState(() => _filter = 'Suspended')),
          const Spacer(),
          ListTile(
            leading: const Icon(Icons.logout_rounded, color: AppTheme.error),
            title: const Text('Sign Out', style: TextStyle(color: AppTheme.error)),
            onTap: () => AuthService().signOut(),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_filter, style: const TextStyle(color: AppTheme.textLight, fontSize: 28, fontWeight: FontWeight.bold)),
          Text('Manage and vet incoming therapist applications', style: TextStyle(color: AppTheme.secondary, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _buildTherapistList() {
    return StreamBuilder<QuerySnapshot>(
      stream: DatabaseService().getAllTherapists(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
        }
        
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return const Center(child: Text('No therapists found.', style: TextStyle(color: AppTheme.secondary)));
        }

        var docs = snapshot.data!.docs;
        
        // Filter logic
        if (_filter == 'Pending') {
          docs = docs.where((d) => (d.data() as Map)['profile']['isVerified'] == false).toList();
        } else if (_filter == 'Verified') {
          docs = docs.where((d) => (d.data() as Map)['profile']['isVerified'] == true).toList();
        } else if (_filter == 'Suspended') {
          docs = docs.where((d) => (d.data() as Map)['isSuspended'] == true).toList();
        }

        return ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final data = docs[index].data() as Map<String, dynamic>;
            final profile = data['profile'] as Map<String, dynamic>;
            final uid = docs[index].id;
            
            return _TherapistRow(uid: uid, data: data, profile: profile);
          },
        );
      },
    );
  }
}

class _SidebarItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarItem({required this.icon, required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: selected ? AppTheme.primary : AppTheme.secondary),
      title: Text(label, style: TextStyle(color: selected ? AppTheme.textLight : AppTheme.secondary, fontWeight: selected ? FontWeight.bold : FontWeight.normal)),
      onTap: onTap,
      tileColor: selected ? AppTheme.primary.withOpacity(0.05) : null,
    );
  }
}

class _TherapistRow extends StatelessWidget {
  final String uid;
  final Map<String, dynamic> data;
  final Map<String, dynamic> profile;

  const _TherapistRow({required this.uid, required this.data, required this.profile});

  @override
  Widget build(BuildContext context) {
    final bool isVerified = profile['isVerified'] ?? false;
    final bool isSuspended = data['isSuspended'] ?? false;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
      ),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: AppTheme.primary.withOpacity(0.1),
              child: Text(profile['fullName'][0].toUpperCase(), style: const TextStyle(color: AppTheme.primary)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(profile['fullName'], style: const TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
                  Text(profile['education'], style: const TextStyle(color: AppTheme.secondary, fontSize: 12)),
                ],
              ),
            ),
            _StatusBadge(isVerified: isVerified, isSuspended: isSuspended),
          ],
        ),
        children: [
          const Divider(color: AppTheme.secondary, height: 32),
          // ── Detailed View ──────────────────────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DetailItem(label: 'Email Address', value: data['email'] ?? 'N/A'),
                    _DetailItem(label: 'NIN / National ID', value: profile['nationalId'] ?? 'N/A'),
                    _DetailItem(label: 'Experience', value: profile['experience'] ?? 'N/A'),
                    _DetailItem(label: 'Languages', value: (profile['languages'] as List?)?.join(', ') ?? 'N/A'),
                    _DetailItem(label: 'Phone', value: profile['phoneNumber'] ?? 'N/A'),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _DetailItem(label: 'Availability', value: (profile['availability'] as List?)?.join(', ') ?? 'N/A'),
                    _DetailItem(label: 'Specialisations', value: (profile['specialisations'] as List?)?.join(', ') ?? 'N/A'),
                    _DetailItem(label: 'Applied At', value: data['createdAt'] ?? 'N/A'),
                  ],
                ),
              ),
              // ── Actions ────────────────────────────────────────────────────
              Column(
                children: [
                  if (!isVerified)
                    ElevatedButton.icon(
                      onPressed: () => DatabaseService().updateTherapistStatus(uid, isVerified: true),
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text('Approve'),
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                    ),
                  if (isVerified)
                    OutlinedButton.icon(
                      onPressed: () => DatabaseService().updateTherapistStatus(uid, isVerified: false),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('Unverify'),
                      style: OutlinedButton.styleFrom(foregroundColor: AppTheme.error, side: const BorderSide(color: AppTheme.error)),
                    ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: () => DatabaseService().updateTherapistStatus(uid, isSuspended: !isSuspended),
                    icon: Icon(isSuspended ? Icons.play_arrow_rounded : Icons.pause_rounded, size: 18),
                    label: Text(isSuspended ? 'Resume' : 'Suspend'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: isSuspended ? AppTheme.primary : AppTheme.error,
                      foregroundColor: AppTheme.background,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final bool isVerified;
  final bool isSuspended;

  const _StatusBadge({required this.isVerified, required this.isSuspended});

  @override
  Widget build(BuildContext context) {
    if (isSuspended) {
      return _Badge(label: 'Suspended', color: AppTheme.error);
    }
    return isVerified 
      ? const _Badge(label: 'Verified', color: Colors.green)
      : const _Badge(label: 'Pending', color: Colors.orange);
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.12), borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withOpacity(0.3))),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.bold)),
    );
  }
}

class _DetailItem extends StatelessWidget {
  final String label;
  final String value;
  const _DetailItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.secondary, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(color: AppTheme.textLight, fontSize: 14)),
        ],
      ),
    );
  }
}
