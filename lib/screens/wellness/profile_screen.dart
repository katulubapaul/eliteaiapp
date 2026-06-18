import 'package:flutter/material.dart';
import 'package:country_picker/country_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/database_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  
  // User Data
  String _userName = 'User';
  String _userEmail = '';
  
  // Multi-NOK Data
  final List<_KinContact> _kinContacts = [];
  
  bool _isLoading = false;
  bool _isSaving = false;

  final List<String> _ugandanLanguages = [
    'English', 'Luganda', 'Runyankole', 'Lusoga', 'Rukiga', 'Lugishu', 
    'Runyoro', 'Rutooro', 'Alur', 'Ateso', 'Acholi', 
    'Lango', 'Madi', 'Samia', 'Kakwa', 'Sebei', 
    'Karamojong', 'Lugbara', 'Kumam'
  ];

  final List<String> _relationships = [
    'Parent', 'Spouse', 'Sibling', 'Child', 'Friend', 'Guardian', 'Colleague', 'Other'
  ];

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    setState(() => _isLoading = true);
    try {
      final uid = AuthService().currentUid;
      if (uid != null) {
        final snap = await DatabaseService().getUserProfile(uid);
        if (snap.exists) {
          final data = snap.data() as Map<String, dynamic>;
          
          // Load User Identity
          final profileMap = data['profile'] as Map<String, dynamic>?;
          _userName = profileMap?['name'] ?? profileMap?['fullName'] ?? profileMap?['username'] ?? 'User';
          _userEmail = data['email'] ?? '';

          // Load Next of Kin from subcollection
          final nokList = await DatabaseService().getNextOfKin(uid);
          if (nokList.isNotEmpty) {
            for (var item in nokList) {
              _kinContacts.add(_KinContact.fromMap(item));
            }
          } else {
            // Check legacy field for migration
            final legacyNok = data['nextOfKin'];
            if (legacyNok is List) {
              for (var item in legacyNok) {
                _kinContacts.add(_KinContact.fromMap(item as Map<String, dynamic>));
              }
            } else if (legacyNok is Map) {
              _kinContacts.add(_KinContact.fromMap(legacyNok as Map<String, dynamic>));
            }
          }

          // Do not add empty slots automatically; let _buildEmptyKinState handle the UI
        }
      }
    } catch (e) {
      debugPrint('Error loading profile: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveProfile() async {
    // Note: Individual validations are now handled in the _KinFormSheet modal.
    setState(() => _isSaving = true);
    try {
      final uid = AuthService().currentUid;
      if (uid != null) {
        // 1. Save general profile updates (excluding NOK)
        await DatabaseService().saveUserProfile(uid, {
          'preferredLanguages': _kinContacts.isNotEmpty ? _kinContacts[0].selectedLanguages.toList() : [],
        });

        // 2. Save NOK to subcollection
        await DatabaseService().saveNextOfKin(uid, _kinContacts.map((e) => e.toMap()).toList());

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Profile updated successfully'), backgroundColor: AppTheme.primary),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving profile: $e'), backgroundColor: AppTheme.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _launchEmail() async {
    final Uri emailLaunchUri = Uri(
      scheme: 'mailto',
      path: 'eliteaiappug@gmail.com',
      query: 'subject=Support Request&body=Hi ELITE AI Team,',
    );
    try {
      if (await canLaunchUrl(emailLaunchUri)) {
        await launchUrl(emailLaunchUri);
      } else {
        throw 'Could not launch email app';
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open email app. Please email us at eliteaiappug@gmail.com'), backgroundColor: AppTheme.error),
        );
      }
    }
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Sign Out?', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
        content: const Text('You will need to log back in to access your wellness journey.', style: TextStyle(color: AppTheme.secondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Sign Out', style: TextStyle(color: AppTheme.background, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await AuthService().signOut();
    }
  }

  Future<void> _deleteAccount() async {
    final confirm1 = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Delete Account?', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.bold)),
        content: const Text(
          'This will permanently erase all your data, chats, and assessments. This action cannot be undone.',
          style: TextStyle(color: AppTheme.secondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep My Account')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: const Text('Next', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm1 != true) return;

    final confirm2 = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Final Confirmation', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.bold)),
        content: const Text(
          'Are you absolutely sure? All progress will be lost forever.',
          style: TextStyle(color: AppTheme.secondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.error, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: const Text('Delete Everything', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm2 == true) {
      // SECURITY PRE-CHECK: Ensure session is recent BEFORE wiping any data.
      // This prevents the scenario where data is wiped but Auth deletion fails.
      if (!AuthService().isSessionRecent()) {
        _showReauthRequiredDialog();
        return;
      }

      setState(() => _isLoading = true);
      try {
        final uid = AuthService().currentUid;
        if (uid != null) {
          // 1. Wipe Firestore data while we definitely have the token
          await DatabaseService().deleteUserHistory(uid);
          
          // 2. Attempt to delete the Auth record
          await AuthService().deleteAuthUser();
          
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Account and data deleted successfully'), backgroundColor: Colors.black),
            );
          }
        }
      } catch (e) {
        if (e == 'reauthentication-required') {
          if (mounted) {
            _showReauthRequiredDialog();
          }
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.error),
            );
          }
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  void _showReauthRequiredDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.security_rounded, color: AppTheme.primary),
            SizedBox(width: 12),
            Text('Security Check', style: TextStyle(color: AppTheme.textLight)),
          ],
        ),
        content: const Text(
          'For your security, deleting your account requires a very recent login. \n\n'
          'Please sign out and sign back in once more to verify your identity, then you can delete your account permanently.',
          style: TextStyle(color: AppTheme.secondary),
        ),
        actions: [
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              AuthService().signOut();
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
            child: const Text('Sign Out & Verify', style: TextStyle(color: AppTheme.background, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showKinForm({_KinContact? contact, int? index}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _KinFormSheet(
        contact: contact,
        onSave: (newContact) {
          setState(() {
            if (index != null) {
              _kinContacts[index] = newContact;
            } else {
              _kinContacts.add(newContact);
            }
          });
          _saveProfile();
        },
        ugandanLanguages: _ugandanLanguages,
        relationships: _relationships,
      ),
    );
  }

  void _removeKin(int index) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Remove Contact?', style: TextStyle(color: AppTheme.textLight)),
        content: const Text('Are you sure you want to remove this recovery contact?', style: TextStyle(color: AppTheme.secondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove', style: TextStyle(color: AppTheme.error))),
        ],
      ),
    );

    if (confirm == true) {
      setState(() => _kinContacts.removeAt(index));
      _saveProfile();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        title: const Text('Profile & Safety', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildUserHeader(),
            const SizedBox(height: 32),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Recovery Contacts', style: TextStyle(color: AppTheme.textLight, fontSize: 18, fontWeight: FontWeight.bold)),
                if (_kinContacts.length < 5)
                  ElevatedButton.icon(
                    onPressed: () => _showKinForm(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: AppTheme.background,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    ),
                  ),
              ],
            ),
            const Text('Trusted people notified in case of emergency.', style: TextStyle(color: AppTheme.secondary, fontSize: 12)),
            const SizedBox(height: 16),
            
            if (_kinContacts.isEmpty)
              _buildEmptyKinState()
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _kinContacts.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, index) => _buildKinSummaryCard(index),
              ),
            
            const SizedBox(height: 40),
            _buildSectionTitle('SUPPORT'),
            _buildSupportTile(),
            
            const SizedBox(height: 48),
            _buildSectionTitle('ACCOUNT CONTROLS'),
            _buildSignOutButton(),
            const SizedBox(height: 16),
            _buildDeleteButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyKinState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.primary.withOpacity(0.1), style: BorderStyle.solid),
      ),
      child: Column(
        children: [
          Icon(Icons.people_outline, size: 48, color: AppTheme.primary.withOpacity(0.3)),
          const SizedBox(height: 16),
          const Text('No contacts added yet', style: TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('Add up to 5 trusted people for your safety.', textAlign: TextAlign.center, style: TextStyle(color: AppTheme.secondary, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildKinSummaryCard(int index) {
    final kin = _kinContacts[index];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.primary.withOpacity(0.05)),
      ),
      child: Row(
        children: [
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(color: AppTheme.primary.withOpacity(0.1), shape: BoxShape.circle),
            child: const Icon(Icons.person, color: AppTheme.primary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(kin.name, style: const TextStyle(color: AppTheme.textLight, fontWeight: FontWeight.bold, fontSize: 15)),
                Text(kin.relationship ?? 'Contact', style: const TextStyle(color: AppTheme.secondary, fontSize: 12)),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit_outlined, color: AppTheme.primary, size: 20),
            onPressed: () => _showKinForm(contact: kin, index: index),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: AppTheme.error, size: 20),
            onPressed: () => _removeKin(index),
          ),
        ],
      ),
    );
  }

  Widget _buildSupportTile() {
    return GestureDetector(
      onTap: _launchEmail,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.primary.withOpacity(0.1))),
        child: Row(
          children: [
            const Icon(Icons.email_outlined, color: AppTheme.primary),
            const SizedBox(width: 16),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Help Email', style: TextStyle(color: AppTheme.textLight, fontSize: 14, fontWeight: FontWeight.bold)),
                  Text('eliteaiappug@gmail.com', style: TextStyle(color: AppTheme.secondary, fontSize: 13)),
                ],
              ),
            ),
            const Icon(Icons.open_in_new, color: AppTheme.secondary, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildUserHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.primary.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          Container(
            width: 60, height: 60,
            decoration: BoxDecoration(color: AppTheme.primary.withOpacity(0.15), shape: BoxShape.circle),
            child: Center(child: Text(_userName.isNotEmpty ? _userName[0].toUpperCase() : 'U', style: const TextStyle(color: AppTheme.primary, fontSize: 24, fontWeight: FontWeight.bold))),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_userName, style: const TextStyle(color: AppTheme.textLight, fontSize: 18, fontWeight: FontWeight.bold)),
                Text(_userEmail, style: const TextStyle(color: AppTheme.secondary, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSignOutButton() {
    return Container(
      width: double.infinity,
      height: 58,
      child: ElevatedButton.icon(
        onPressed: _logout,
        icon: const Icon(Icons.logout_rounded, color: AppTheme.textLight),
        label: const Text('Sign Out', style: TextStyle(color: AppTheme.textLight, fontSize: 16, fontWeight: FontWeight.bold)),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.surface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: AppTheme.primary.withOpacity(0.3), width: 1.5),
          ),
          shadowColor: AppTheme.primary.withOpacity(0.2),
        ),
      ),
    );
  }

  Widget _buildDeleteButton() {
    return InkWell(
      onTap: _deleteAccount,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: AppTheme.error.withOpacity(0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppTheme.error.withOpacity(0.25)),
        ),
        child: const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.delete_forever_rounded, color: AppTheme.error, size: 20),
              SizedBox(width: 8),
              Text('Delete My Data Permanently', style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.bold, fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(title, style: const TextStyle(color: AppTheme.secondary, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
    );
  }
}

class _KinContact {
  String name;
  String phone;
  Country country;
  String? relationship;
  Set<String> selectedLanguages;

  _KinContact({
    this.name = '',
    this.phone = '',
    String countryCode = 'UG',
    this.relationship,
    List<String> languages = const [],
  })  : country = Country.parse(countryCode),
        selectedLanguages = Set.from(languages);

  Map<String, dynamic> toMap() => {
    'fullName': name.trim(),
    'phone': phone.trim(),
    'countryCode': country.countryCode,
    'relationship': relationship,
    'languages': selectedLanguages.toList(),
  };

  static _KinContact fromMap(Map<String, dynamic> map) {
    var langs = map['languages'] as List<dynamic>?;
    return _KinContact(
      name: map['fullName'] ?? '',
      phone: map['phone'] ?? '',
      countryCode: map['countryCode'] ?? 'UG',
      relationship: map['relationship'],
      languages: langs?.map((e) => e.toString()).toList() ?? [],
    );
  }
}

class _KinFormSheet extends StatefulWidget {
  final _KinContact? contact;
  final Function(_KinContact) onSave;
  final List<String> ugandanLanguages;
  final List<String> relationships;

  const _KinFormSheet({
    this.contact,
    required this.onSave,
    required this.ugandanLanguages,
    required this.relationships,
  });

  @override
  State<_KinFormSheet> createState() => _KinFormSheetState();
}

class _KinFormSheetState extends State<_KinFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late _KinContact _tempContact;
  late TextEditingController _nameCtrl;
  late TextEditingController _phoneCtrl;

  @override
  void initState() {
    super.initState();
    _tempContact = widget.contact != null 
      ? _KinContact.fromMap(widget.contact!.toMap()) 
      : _KinContact();
    _nameCtrl = TextEditingController(text: _tempContact.name);
    _phoneCtrl = TextEditingController(text: _tempContact.phone);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        top: 24, left: 24, right: 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    widget.contact == null ? 'Add Recovery Contact' : 'Edit Contact',
                    style: const TextStyle(color: AppTheme.textLight, fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  IconButton(icon: const Icon(Icons.close, color: AppTheme.secondary), onPressed: () => Navigator.pop(context)),
                ],
              ),
              const SizedBox(height: 24),
              
              _buildTextField('Full Name', Icons.person_rounded, _nameCtrl, validator: (v) => v?.isEmpty == true ? 'Required' : null),
              const SizedBox(height: 16),
              _buildPhoneField(),
              const SizedBox(height: 16),
              _buildDropdown('Relationship', Icons.favorite_rounded, widget.relationships),
              
              const SizedBox(height: 24),
              const Text('Preferred Languages', style: TextStyle(color: AppTheme.textLight, fontSize: 13, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8, runSpacing: 8,
                children: widget.ugandanLanguages.map((lang) {
                  final isSelected = _tempContact.selectedLanguages.contains(lang);
                  return FilterChip(
                    label: Text(lang, style: TextStyle(fontSize: 11, color: isSelected ? AppTheme.background : AppTheme.secondary)),
                    selected: isSelected,
                    selectedColor: AppTheme.primary,
                    checkmarkColor: AppTheme.background,
                    backgroundColor: AppTheme.surface,
                    onSelected: (val) => setState(() {
                      if (val) _tempContact.selectedLanguages.add(lang);
                      else _tempContact.selectedLanguages.remove(lang);
                    }),
                  );
                }).toList(),
              ),
              
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: () {
                    if (_formKey.currentState!.validate()) {
                      _tempContact.name = _nameCtrl.text;
                      _tempContact.phone = _phoneCtrl.text;
                      widget.onSave(_tempContact);
                      Navigator.pop(context);
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  child: const Text('Save Contact', style: TextStyle(color: AppTheme.background, fontWeight: FontWeight.bold, fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(String label, IconData icon, TextEditingController ctrl, {String? Function(String?)? validator}) {
    return TextFormField(
      controller: ctrl,
      validator: validator,
      style: const TextStyle(color: AppTheme.textLight, fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppTheme.primary, size: 18),
        filled: true, fillColor: AppTheme.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      ),
    );
  }

  Widget _buildPhoneField() {
    return Container(
      decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          InkWell(
            onTap: () {
              showCountryPicker(
                context: context,
                onSelect: (c) => setState(() => _tempContact.country = c),
                countryListTheme: const CountryListThemeData(backgroundColor: AppTheme.surface, textStyle: TextStyle(color: AppTheme.textLight)),
              );
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Text('${_tempContact.country.flagEmoji} +${_tempContact.country.phoneCode}', style: const TextStyle(color: AppTheme.textLight)),
            ),
          ),
          Expanded(
            child: TextFormField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              style: const TextStyle(color: AppTheme.textLight, fontSize: 14),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Phone required';
                // Remove spaces/dashes if any
                final val = v.trim().replaceAll(RegExp(r'[\s\-]'), '');
                if (!RegExp(r'^\d{9}$').hasMatch(val)) return 'Must be exactly 9 digits';
                return null;
              },
              maxLength: 9,
              decoration: const InputDecoration(
                hintText: 'Phone Number', 
                border: InputBorder.none, 
                contentPadding: EdgeInsets.symmetric(horizontal: 16),
                counterText: "", // Hide the counter for a cleaner look
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown(String label, IconData icon, List<String> items) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(14)),
      child: DropdownButtonFormField<String>(
        value: _tempContact.relationship,
        items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
        onChanged: (v) => setState(() => _tempContact.relationship = v),
        dropdownColor: AppTheme.surface,
        style: const TextStyle(color: AppTheme.textLight),
        decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon, color: AppTheme.primary, size: 18), border: InputBorder.none),
      ),
    );
  }
}
