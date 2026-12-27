import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../services/supabase_service.dart';
import 'main_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  
  DateTime? _selectedDob;
  bool _isLoading = false;
  bool _obscurePassword = true;
  
  bool _confirmAge = false;
  bool _agreeToTos = false;
  bool _agreeToPrivacy = false;

  Future<void> _pickDob() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now().subtract(const Duration(days: 365 * 18)),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: ColorScheme.dark(
              primary: context.colors.primary,
              onPrimary: Colors.white,
              surface: const Color(0xFF231016),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDob = picked;
      });
    }
  }

  bool _is18OrOlder() {
    if (_selectedDob == null) return false;
    final today = DateTime.now();
    int age = today.year - _selectedDob!.year;
    if (today.month < _selectedDob!.month || 
        (today.month == _selectedDob!.month && today.day < _selectedDob!.day)) {
      age--;
    }
    return age >= 18;
  }

  Future<void> _signUp() async {
    setState(() => _isLoading = true);
    try {
      final name = _nameController.text.trim();
      final phone = _phoneController.text.trim();
      final email = _emailController.text.trim();
      final password = _passwordController.text;
      
      if (name.isEmpty) throw Exception('Please enter your full name.');
      if (email.isEmpty) throw Exception('Please enter your email.');
      if (password.length < 8) {
        throw Exception('Password must be at least 8 characters long.');
      }
      if (_selectedDob == null) throw Exception('Please select your Date of Birth.');
      if (!_is18OrOlder()) throw Exception('You must be 18 years or older to use this app.');
      if (!_confirmAge || !_agreeToTos || !_agreeToPrivacy) {
        throw Exception('Please agree to all checkboxes to continue.');
      }
      
      await SupabaseService.client.auth.signUp(
        email: email,
        password: password,
        data: {
          'full_name': name,
          'phone': phone,
          'dob': _selectedDob!.toIso8601String(),
        }
      );
      
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainScreen()),
        );
      }
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (e is AuthException) msg = e.message;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg, style: const TextStyle(color: Colors.white)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _isLoading = true);
    try {
      await SupabaseService.signInWithGoogle();
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainScreen()),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: ${e.toString()}', style: const TextStyle(color: Colors.white)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.bgBase,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.colors.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Create Account',
                style: AppTheme.font(
                  color: context.colors.textPrimary,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Join Sattam AI to securely manage your legal cases and documents.',
                style: AppTheme.font(
                  color: context.colors.textMuted,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 32),
              
              _buildTextField('Full Name', Icons.person_outline, _nameController),
              const SizedBox(height: 16),
              
              _buildTextField('Mobile Number', Icons.phone_android_rounded, _phoneController, isNumeric: true),
              const SizedBox(height: 16),
              
              _buildTextField('Email Address', Icons.email_outlined, _emailController),
              const SizedBox(height: 16),
              
              _buildDobField(),
              const SizedBox(height: 16),
              
              _buildPasswordField(),
              const SizedBox(height: 24),
              
              _buildCheckbox(
                'I confirm that I am at least 18 years old.',
                _confirmAge,
                (v) => setState(() => _confirmAge = v ?? false)
              ),
              _buildCheckbox(
                'I agree to the Terms of Service.',
                _agreeToTos,
                (v) => setState(() => _agreeToTos = v ?? false)
              ),
              _buildCheckbox(
                'I agree to the Privacy Policy.',
                _agreeToPrivacy,
                (v) => setState(() => _agreeToPrivacy = v ?? false)
              ),
              
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _signUp,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  child: _isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : Text(
                          'Create Account',
                          style: AppTheme.font(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(child: Divider(color: context.colors.borderSubtle)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text('OR', style: AppTheme.font(color: context.colors.textMuted)),
                  ),
                  Expanded(child: Divider(color: context.colors.borderSubtle)),
                ],
              ),
              const SizedBox(height: 24),
              
              SizedBox(
                width: double.infinity,
                height: 56,
                child: OutlinedButton.icon(
                  onPressed: _isLoading ? null : _signInWithGoogle,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: context.colors.surface,
                    side: BorderSide(color: context.colors.borderStrong),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  icon: Image.asset(
                    'assets/images/google_logo.png',
                    height: 24,
                  ),
                  label: Text(
                    'Continue with Google',
                    style: AppTheme.font(
                      color: context.colors.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    "Already have an account? ",
                    style: AppTheme.font(color: context.colors.textMuted),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Text(
                      'Sign In',
                      style: AppTheme.font(
                        color: context.colors.primary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(String hint, IconData icon, TextEditingController controller, {bool isNumeric = false}) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.borderStrong.withValues(alpha: 0.7)),
      ),
      child: TextField(
        controller: controller,
        keyboardType: isNumeric ? TextInputType.phone : TextInputType.text,
        style: AppTheme.font(color: context.colors.textPrimary, fontSize: 15),
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
          hintText: hint,
          hintStyle: AppTheme.font(color: context.colors.textMuted, fontSize: 15),
          icon: Icon(icon, color: context.colors.textMuted, size: 22),
        ),
      ),
    );
  }

  Widget _buildPasswordField() {
    return Container(
      height: 56,
      padding: const EdgeInsets.only(left: 16, right: 4),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.colors.borderStrong.withValues(alpha: 0.7)),
      ),
      child: TextField(
        controller: _passwordController,
        obscureText: _obscurePassword,
        textAlignVertical: TextAlignVertical.center,
        style: AppTheme.font(color: context.colors.textPrimary, fontSize: 15),
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: EdgeInsets.zero,
          hintText: 'Password',
          hintStyle: AppTheme.font(color: context.colors.textMuted, fontSize: 15),
          icon: Icon(Icons.lock_outline, color: context.colors.textMuted, size: 22),
          suffixIcon: IconButton(
            icon: Icon(
              _obscurePassword ? Icons.visibility_off : Icons.visibility,
              color: context.colors.textMuted,
              size: 20,
            ),
            onPressed: () {
              setState(() => _obscurePassword = !_obscurePassword);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDobField() {
    return GestureDetector(
      onTap: _pickDob,
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: context.colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.colors.borderStrong.withValues(alpha: 0.7)),
        ),
        child: Row(
          children: [
            Icon(Icons.cake_outlined, color: context.colors.textMuted, size: 22),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                _selectedDob == null
                    ? 'Date of Birth (18+)'
                    : '${_selectedDob!.day}/${_selectedDob!.month}/${_selectedDob!.year}',
                overflow: TextOverflow.ellipsis,
                style: AppTheme.font(
                  color: _selectedDob == null ? context.colors.textMuted : context.colors.textPrimary,
                  fontSize: 15,
                ),
              ),
            ),
            Icon(Icons.calendar_today_outlined, color: context.colors.textMuted, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckbox(String title, bool value, Function(bool?) onChanged) {
    return Theme(
      data: ThemeData(unselectedWidgetColor: context.colors.textMuted),
      child: CheckboxListTile(
        title: Text(
          title,
          style: AppTheme.font(color: context.colors.textPrimary, fontSize: 14),
        ),
        value: value,
        onChanged: onChanged,
        activeColor: context.colors.primary,
        checkColor: AppTheme.ivory,
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        dense: true,
      ),
    );
  }
}
