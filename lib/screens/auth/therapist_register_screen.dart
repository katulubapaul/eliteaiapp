import 'package:flutter/material.dart';
import 'package:country_picker/country_picker.dart';
import '../../theme/app_theme.dart';
import '../../services/auth_service.dart';
import '../../services/database_service.dart';
import '../terms_and_conditions_screen.dart';
import 'login_screen.dart';

class TherapistRegisterScreen extends StatefulWidget {
  const TherapistRegisterScreen({super.key});

  @override
  State<TherapistRegisterScreen> createState() => _TherapistRegisterScreenState();
}

class _TherapistRegisterScreenState extends State<TherapistRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  
  final _legalNameController = TextEditingController();
  final _nationalIdController = TextEditingController();
  final _educationController = TextEditingController();
  final _phoneController = TextEditingController();

  DateTime? _dateOfBirth;
  String? _gender;
  String? _experience;
  Country _selectedCountry = Country.worldWide;

  List<String> _selectedLanguages = [];
  List<String> _selectedSpecialisations = [];
  List<String> _selectedAvailability = [];

  bool _isLoading = false;
  bool _obscureText = true;
  bool _agreedToTerms = false;

  final List<String> _ugandanLanguages = [
    'English', 'Luganda', 'Swahili', 'Runyankore', 'Lusoga', 
    'Acholi', 'Lango', 'Iteso', 'Lugbara', 'Runyoro', 
    'Lumasaba', 'Rukiga', 'Rutoro'
  ];

  final List<String> _specialisations = [
    'Addiction & Substance Use',
    'Trauma & Psychotrauma',
    'Anxiety & Mood Disorders',
    'Psychotic Disorders',
    'Psychosexual Therapy'
  ];

  final List<String> _daysOfWeek = [
    'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
  ];

  final List<String> _genders = ['Male', 'Female', 'Other', 'Prefer not to say'];
  final List<String> _experienceLevels = List.generate(10, (i) => '${i + 1} Year${i == 0 ? '' : 's'}')..add('10+ Years');

  @override
  void initState() {
    super.initState();
    _selectedCountry = Country.parse('UG'); // Default to Uganda
  }

  void _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(2000),
      firstDate: DateTime(1920),
      lastDate: DateTime.now().subtract(const Duration(days: 365 * 18)), // Must be at least 18
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: const ColorScheme.dark(
              primary: AppTheme.primary,
              onPrimary: AppTheme.background,
              surface: AppTheme.surface,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() => _dateOfBirth = picked);
    }
  }

  void _showMultiSelect(String title, List<String> items, List<String> selectedItems, Function(List<String>) onConfirm) async {
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => _MultiSelectDialog(
        title: title,
        items: items,
        initialSelected: selectedItems,
      ),
    );
    if (result != null) {
      setState(() => onConfirm(result));
    }
  }

  void _register() async {
    if (_formKey.currentState!.validate()) {
      if (_dateOfBirth == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your Date of Birth'), backgroundColor: AppTheme.error));
        return;
      }
      if (_gender == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select your Gender'), backgroundColor: AppTheme.error));
        return;
      }
      if (_experience == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select Years of Experience'), backgroundColor: AppTheme.error));
        return;
      }
      if (_selectedLanguages.isEmpty || _selectedSpecialisations.isEmpty || _selectedAvailability.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill out Languages, Specialisations, and Availability'), backgroundColor: AppTheme.error));
        return;
      }
      if (!_agreedToTerms) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please read and agree to the Terms and Conditions'), backgroundColor: AppTheme.error));
        return;
      }

      setState(() => _isLoading = true);
      try {
        final email = _emailController.text.trim();
        final creds = await AuthService().signUpWithEmail(email, _passwordController.text);
        
        if (creds?.user != null) {
          final dobString = '${_dateOfBirth!.year}-${_dateOfBirth!.month.toString().padLeft(2, '0')}-${_dateOfBirth!.day.toString().padLeft(2, '0')}';
          final phoneWithCode = '+${_selectedCountry.phoneCode}${_phoneController.text.trim()}';

          await DatabaseService().saveUserProfile(creds!.user!.uid, {
            'email': email,
            'role': 'expert',
            'isProfileComplete': true,
            'createdAt': DateTime.now().toIso8601String(),
            'profile': {
              'fullName': _legalNameController.text.trim(),
              'nationalId': _nationalIdController.text.trim().toUpperCase(),
              'dateOfBirth': dobString,
              'gender': _gender,
              'phoneNumber': phoneWithCode,
              'education': _educationController.text.trim(),
              'experience': _experience,
              'languages': _selectedLanguages,
              'specialisations': _selectedSpecialisations,
              'availability': _selectedAvailability,
              'isVerified': false, // Verification pending
            }
          });
          // Navigation is handled at the root (main.dart) by the auth state listener
        }
      } catch (e) {
        String message = 'Registration failed. Please try again.';
        final errStr = e.toString().toLowerCase();

        if (errStr.contains('email-already-in-use')) {
          message = 'An account already exists with that email.';
        } else if (errStr.contains('weak-password')) {
          message = 'The password provided is too weak.';
        } else if (errStr.contains('invalid-email')) {
          message = 'The email address is badly formatted.';
        } else if (errStr.contains('network-request-failed')) {
          message = 'Network error. Please check your internet connection.';
        }
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(child: Text(message, style: const TextStyle(color: Colors.white, fontSize: 14))),
                ],
              ),
              backgroundColor: AppTheme.error,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              duration: const Duration(seconds: 4),
              elevation: 4,
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _legalNameController.dispose();
    _nationalIdController.dispose();
    _educationController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppTheme.textLight),
        title: const Text('Expert Application', style: TextStyle(color: AppTheme.textLight, fontSize: 18)),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => const LoginScreen()),
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Professional Registration', style: TextStyle(color: AppTheme.textLight, fontSize: 28, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                const Text('Provide your legal details to join the ELITE AI network as a licensed therapist helping individuals.', style: TextStyle(color: AppTheme.secondary, fontSize: 14)),
                const SizedBox(height: 32),

                // -- Identity & Account --
                const _SectionTitle('Account Details'),
                _buildTextField('Email Address', Icons.email_outlined, _emailController, keyboardType: TextInputType.emailAddress, validator: _emailValidator),
                const SizedBox(height: 16),
                _buildPasswordField('Password', _passwordController, validator: _passwordValidator),
                const SizedBox(height: 16),
                _buildPasswordField('Confirm Password', _confirmPasswordController, validator: _confirmPasswordValidator),
                const SizedBox(height: 32),

                // -- Legal Information --
                const _SectionTitle('Legal Identity'),
                _buildTextField('Full Legal Name', Icons.badge_outlined, _legalNameController),
                const SizedBox(height: 16),
                _buildTextField('National ID Number (NIN)', Icons.credit_card_outlined, _nationalIdController, validator: (v) {
                  if (v == null || v.isEmpty) return 'Please enter your NIN';
                  if (v.trim().length != 14) return 'NIN must be exactly 14 characters';
                  return null;
                }),
                const SizedBox(height: 16),
                
                // DOB & Gender
                GestureDetector(
                  onTap: _pickDate,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                    decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        const Icon(Icons.cake_outlined, color: AppTheme.secondary, size: 20),
                        const SizedBox(width: 12),
                        Text(
                          _dateOfBirth == null ? 'Date of Birth' : '${_dateOfBirth!.year}-${_dateOfBirth!.month}-${_dateOfBirth!.day}',
                          style: TextStyle(color: _dateOfBirth == null ? AppTheme.secondary : AppTheme.textLight, fontSize: 16),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: _gender,
                  dropdownColor: AppTheme.surface,
                  hint: const Text('Gender', style: TextStyle(color: AppTheme.secondary)),
                  items: _genders.map((g) => DropdownMenuItem(value: g, child: Text(g, style: const TextStyle(color: AppTheme.textLight)))).toList(),
                  onChanged: (val) => setState(() => _gender = val),
                  decoration: _dropdownDecoration(),
                ),
                const SizedBox(height: 16),

                // Phone
                Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        showCountryPicker(
                          context: context,
                          countryListTheme: CountryListThemeData(
                            backgroundColor: AppTheme.surface,
                            textStyle: const TextStyle(color: AppTheme.textLight),
                            searchTextStyle: const TextStyle(color: AppTheme.textLight),
                            bottomSheetHeight: MediaQuery.of(context).size.height * 0.7,
                          ),
                          onSelect: (c) => setState(() => _selectedCountry = c),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                        decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
                        child: Text('${_selectedCountry.flagEmoji} +${_selectedCountry.phoneCode}', style: const TextStyle(color: AppTheme.textLight, fontSize: 16)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildTextField('Phone Number', Icons.phone_outlined, _phoneController, keyboardType: TextInputType.phone),
                    ),
                  ],
                ),
                const SizedBox(height: 32),

                // -- Professional Info --
                const _SectionTitle('Professional Profile'),
                _buildTextField('Education Degree', Icons.school_outlined, _educationController),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  value: _experience,
                  dropdownColor: AppTheme.surface,
                  hint: const Text('Years of Experience', style: TextStyle(color: AppTheme.secondary)),
                  items: _experienceLevels.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(color: AppTheme.textLight)))).toList(),
                  onChanged: (val) => setState(() => _experience = val),
                  decoration: _dropdownDecoration(),
                ),
                const SizedBox(height: 16),

                // Multi-selects
                _buildMultiSelectTile('Languages Spoken', _selectedLanguages, () {
                  _showMultiSelect('Select Languages', _ugandanLanguages, _selectedLanguages, (res) => _selectedLanguages = res);
                }),
                const SizedBox(height: 12),
                _buildMultiSelectTile('Specialisations', _selectedSpecialisations, () {
                  _showMultiSelect('Select Specialisations', _specialisations, _selectedSpecialisations, (res) => _selectedSpecialisations = res);
                }),
                const SizedBox(height: 12),
                _buildMultiSelectTile('Availability Slots', _selectedAvailability, () {
                  _showMultiSelect('Select Availability', _daysOfWeek, _selectedAvailability, (res) => _selectedAvailability = res);
                }),

                const SizedBox(height: 16),
                Row(
                  children: [
                    Checkbox(
                      value: _agreedToTerms,
                      onChanged: (val) => setState(() => _agreedToTerms = val ?? false),
                      activeColor: AppTheme.primary,
                      checkColor: AppTheme.background,
                      side: const BorderSide(color: AppTheme.secondary),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const TermsAndConditionsScreen()));
                        },
                        child: const Text(
                          'I have read and agree to the Terms and Conditions',
                          style: TextStyle(
                            color: AppTheme.primary,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _register,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    child: _isLoading
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: AppTheme.background, strokeWidth: 2.5))
                        : const Text('Submit Application', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.background)),
                  ),
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- Helpers ---

  Widget _buildMultiSelectTile(String label, List<String> selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
        decoration: BoxDecoration(color: AppTheme.surface, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(color: AppTheme.secondary, fontSize: 13)),
                  const SizedBox(height: 4),
                  Text(
                    selected.isEmpty ? 'Tap to select...' : selected.join(', '),
                    style: TextStyle(color: selected.isEmpty ? AppTheme.secondary.withOpacity(0.5) : AppTheme.textLight, fontSize: 16),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppTheme.secondary),
          ],
        ),
      ),
    );
  }

  InputDecoration _dropdownDecoration() {
    return InputDecoration(
      filled: true,
      fillColor: AppTheme.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Colors.transparent)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: AppTheme.primary, width: 2)),
    );
  }

  Widget _buildTextField(String label, IconData icon, TextEditingController controller, {TextInputType? keyboardType, String? Function(String?)? validator}) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      style: const TextStyle(color: AppTheme.textLight),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppTheme.secondary),
        prefixIcon: Icon(icon, color: AppTheme.secondary),
        filled: true,
        fillColor: AppTheme.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Colors.transparent)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: AppTheme.primary, width: 2)),
      ),
      validator: validator ?? (value) {
        if (value == null || value.trim().isEmpty) return 'Please provide $label';
        return null;
      },
    );
  }

  Widget _buildPasswordField(String label, TextEditingController controller, {String? Function(String?)? validator}) {
    return TextFormField(
      controller: controller,
      obscureText: _obscureText,
      style: const TextStyle(color: AppTheme.textLight),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppTheme.secondary),
        prefixIcon: const Icon(Icons.lock_outline, color: AppTheme.secondary),
        suffixIcon: IconButton(
          icon: Icon(_obscureText ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: AppTheme.secondary),
          onPressed: () => setState(() => _obscureText = !_obscureText),
        ),
        filled: true,
        fillColor: AppTheme.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: Colors.transparent)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: AppTheme.primary, width: 2)),
      ),
      validator: validator,
    );
  }

  String? _emailValidator(String? value) {
    if (value == null || value.isEmpty) return 'Please enter an email';
    if (!value.contains('@')) return 'Please enter a valid email';
    return null;
  }

  String? _passwordValidator(String? value) {
    if (value == null || value.isEmpty) return 'Please enter a password';
    if (value.length < 6) return 'Password must be at least 6 characters';
    return null;
  }

  String? _confirmPasswordValidator(String? value) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != _passwordController.text) return 'Passwords do not match';
    return null;
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(color: AppTheme.primary, fontSize: 13, fontWeight: FontWeight.bold, letterSpacing: 1.2),
      ),
    );
  }
}

// ── MultiSelect Dialog Component ─────────────────────────────────────────────
class _MultiSelectDialog extends StatefulWidget {
  final String title;
  final List<String> items;
  final List<String> initialSelected;

  const _MultiSelectDialog({required this.title, required this.items, required this.initialSelected});

  @override
  State<_MultiSelectDialog> createState() => _MultiSelectDialogState();
}

class _MultiSelectDialogState extends State<_MultiSelectDialog> {
  final List<String> _selectedItems = [];

  @override
  void initState() {
    super.initState();
    _selectedItems.addAll(widget.initialSelected);
  }

  void _itemChange(String itemValue, bool isSelected) {
    setState(() {
      if (isSelected) {
        _selectedItems.add(itemValue);
      } else {
        _selectedItems.remove(itemValue);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.surface,
      title: Text(widget.title, style: const TextStyle(color: AppTheme.textLight)),
      content: SingleChildScrollView(
        child: ListBody(
          children: widget.items.map((item) {
            return CheckboxListTile(
              value: _selectedItems.contains(item),
              title: Text(item, style: const TextStyle(color: AppTheme.textLight)),
              activeColor: AppTheme.primary,
              checkColor: AppTheme.background,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: (isChecked) => _itemChange(item, isChecked!),
            );
          }).toList(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel', style: TextStyle(color: AppTheme.secondary)),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _selectedItems),
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
          child: const Text('Confirm', style: TextStyle(color: AppTheme.background, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}
