import 'dart:convert';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import '../../theme/app_theme.dart';
import 'evidence_locker_screen.dart';

class LockerAuthScreen extends StatefulWidget {
  static const String biometricPrefKey = 'locker_biometric_enabled';

  const LockerAuthScreen({super.key});

  @override
  State<LockerAuthScreen> createState() => _LockerAuthScreenState();
}

class _LockerAuthScreenState extends State<LockerAuthScreen> {
  static const int _maxAttempts = 5;
  static const int _lockoutSeconds = 30;

  final LocalAuthentication _localAuth = LocalAuthentication();

  String _enteredPin = '';
  String? _savedPinHash;
  String? _savedPinSalt;
  bool _isSettingPin = false;
  bool _hasError = false;
  bool _isLoading = true;
  bool _biometricAvailable = false;
  bool _biometricEnabled = true;
  bool _isAuthenticating = false;
  int _failedAttempts = 0;
  DateTime? _lockoutUntil;

  @override
  void initState() {
    super.initState();
    _checkSavedPin();
  }

  String _generateSalt() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  String _hashPin(String pin, String salt) {
    final bytes = utf8.encode('$salt:$pin');
    return sha256.convert(bytes).toString();
  }

  bool _isLockedOut() {
    if (_lockoutUntil == null) return false;
    if (DateTime.now().isBefore(_lockoutUntil!)) return true;
    _lockoutUntil = null;
    _failedAttempts = 0;
    return false;
  }

  Future<void> _checkSavedPin() async {
    final prefs = await SharedPreferences.getInstance();
    var hash = prefs.getString('locker_pin_hash');
    var salt = prefs.getString('locker_pin_salt');

    // Migrate legacy plaintext PIN if present
    final legacyPin = prefs.getString('locker_pin');
    if (hash == null && legacyPin != null) {
      salt = _generateSalt();
      hash = _hashPin(legacyPin, salt);
      await prefs.setString('locker_pin_salt', salt);
      await prefs.setString('locker_pin_hash', hash);
      await prefs.remove('locker_pin');
    }

    final lockoutMs = prefs.getInt('locker_lockout_until');
    DateTime? lockoutUntil;
    if (lockoutMs != null) {
      final dt = DateTime.fromMillisecondsSinceEpoch(lockoutMs);
      if (DateTime.now().isBefore(dt)) {
        lockoutUntil = dt;
      } else {
        await prefs.remove('locker_lockout_until');
      }
    }

    bool biometricAvailable = false;
    try {
      final supported = await _localAuth.isDeviceSupported();
      final canCheck = await _localAuth.canCheckBiometrics;
      if (supported && canCheck) {
        final enrolled = await _localAuth.getAvailableBiometrics();
        biometricAvailable = enrolled.isNotEmpty;
      }
    } catch (_) {
      biometricAvailable = false;
    }

    final biometricEnabled = prefs.getBool(LockerAuthScreen.biometricPrefKey) ?? true;

    if (!mounted) return;
    setState(() {
      _savedPinHash = hash;
      _savedPinSalt = salt;
      _isSettingPin = hash == null;
      _lockoutUntil = lockoutUntil;
      _failedAttempts = prefs.getInt('locker_failed_attempts') ?? 0;
      _biometricAvailable = biometricAvailable;
      _biometricEnabled = biometricEnabled;
      _isLoading = false;
    });

    if (hash != null && biometricAvailable && biometricEnabled && !_isLockedOut()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _authenticateWithBiometrics();
      });
    }
  }

  Future<void> _authenticateWithBiometrics() async {
    if (_isAuthenticating || _isSettingPin || !_biometricAvailable || !_biometricEnabled) return;
    if (_isLockedOut()) {
      setState(() => _hasError = true);
      return;
    }

    setState(() => _isAuthenticating = true);
    try {
      final didAuthenticate = await _localAuth.authenticate(
        localizedReason: 'Scan your fingerprint to unlock the Evidence Locker',
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
      if (!mounted) return;
      if (didAuthenticate) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('locker_failed_attempts');
        await prefs.remove('locker_lockout_until');
        if (mounted) _navigateToLocker();
      }
    } catch (_) {
      // User cancelled or sensor unavailable; fall back to PIN entry silently.
    } finally {
      if (mounted) setState(() => _isAuthenticating = false);
    }
  }

  void _onKeyPress(String key) {
    if (_isLockedOut()) {
      setState(() => _hasError = true);
      return;
    }
    if (_enteredPin.length < 4) {
      HapticFeedback.lightImpact();
      setState(() {
        _enteredPin += key;
        _hasError = false;
      });

      if (_enteredPin.length == 4) {
        _verifyPin();
      }
    }
  }

  void _onBackspace() {
    if (_enteredPin.isNotEmpty) {
      HapticFeedback.lightImpact();
      setState(() {
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
        _hasError = false;
      });
    }
  }

  Future<void> _verifyPin() async {
    await Future.delayed(const Duration(milliseconds: 200));
    final prefs = await SharedPreferences.getInstance();

    if (_isSettingPin) {
      final salt = _generateSalt();
      final hash = _hashPin(_enteredPin, salt);
      await prefs.setString('locker_pin_salt', salt);
      await prefs.setString('locker_pin_hash', hash);
      await prefs.remove('locker_pin');
      await prefs.remove('locker_failed_attempts');
      await prefs.remove('locker_lockout_until');
      if (mounted) {
        _navigateToLocker();
      }
      return;
    }

    final expectedHash = _savedPinHash;
    final salt = _savedPinSalt;
    final candidateHash = (salt != null) ? _hashPin(_enteredPin, salt) : null;

    if (expectedHash != null && candidateHash == expectedHash) {
      await prefs.remove('locker_failed_attempts');
      await prefs.remove('locker_lockout_until');
      if (mounted) {
        _navigateToLocker();
      }
    } else {
      HapticFeedback.heavyImpact();
      final nextAttempts = _failedAttempts + 1;
      DateTime? nextLockout;
      if (nextAttempts >= _maxAttempts) {
        nextLockout = DateTime.now().add(const Duration(seconds: _lockoutSeconds));
        await prefs.setInt('locker_lockout_until', nextLockout.millisecondsSinceEpoch);
        await prefs.setInt('locker_failed_attempts', 0);
      } else {
        await prefs.setInt('locker_failed_attempts', nextAttempts);
      }
      setState(() {
        _enteredPin = '';
        _hasError = true;
        _failedAttempts = nextLockout != null ? 0 : nextAttempts;
        _lockoutUntil = nextLockout ?? _lockoutUntil;
      });
    }
  }

  void _navigateToLocker() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const EvidenceLockerScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: context.colors.bgBase,
        body: Center(child: CircularProgressIndicator(color: context.colors.primary)),
      );
    }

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
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight - 16),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      children: [
                        const SizedBox(height: 8),
                        Icon(Icons.lock_rounded, size: 52, color: context.colors.primary),
                        const SizedBox(height: 16),
                        Text(
                          _isSettingPin ? 'Set Locker PIN' : 'Enter Locker PIN',
                          style: AppTheme.font(
                            color: context.colors.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _isSettingPin
                              ? 'Create a 4-digit PIN to secure your evidence'
                              : 'Enter your 4-digit PIN to access the vault',
                          textAlign: TextAlign.center,
                          style: AppTheme.font(
                            color: context.colors.textMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 28),
                        // PIN Dots
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: List.generate(4, (index) {
                            final isFilled = index < _enteredPin.length;
                            return Container(
                              margin: const EdgeInsets.symmetric(horizontal: 10),
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _hasError
                                    ? context.colors.sosRed
                                    : isFilled
                                        ? context.colors.primary
                                        : context.colors.surfaceContainerHigh,
                                border: Border.all(
                                  color: _hasError
                                      ? context.colors.sosRed
                                      : isFilled
                                          ? context.colors.primary
                                          : context.colors.borderStrong,
                                  width: 1.5,
                                ),
                              ),
                            );
                          }),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 20,
                          child: _hasError
                              ? Text(
                                  _isLockedOut()
                                      ? 'Too many failed attempts. Please wait 30 seconds.'
                                      : 'Incorrect PIN. Try again.',
                                  style: AppTheme.font(
                                    color: context.colors.sosRed,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                )
                              : null,
                        ),
                      ],
                    ),
                    // Keypad
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      child: Column(
                        children: [
                          _buildKeypadRow(['1', '2', '3']),
                          const SizedBox(height: 14),
                          _buildKeypadRow(['4', '5', '6']),
                          const SizedBox(height: 14),
                          _buildKeypadRow(['7', '8', '9']),
                          const SizedBox(height: 14),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              if (!_isSettingPin && _biometricAvailable && _biometricEnabled)
                                _buildActionKey(
                                  Icons.fingerprint_rounded,
                                  _authenticateWithBiometrics,
                                  color: context.colors.primary,
                                  size: 30,
                                )
                              else
                                const SizedBox(width: 64),
                              _buildKey('0'),
                              _buildActionKey(Icons.backspace_rounded, _onBackspace),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildKeypadRow(List<String> keys) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: keys.map((key) => _buildKey(key)).toList(),
    );
  }

  Widget _buildKey(String text) {
    return Material(
      color: context.colors.surfaceContainer,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _onKeyPress(text),
        child: SizedBox(
          width: 64,
          height: 64,
          child: Center(
            child: Text(
              text,
              style: AppTheme.font(
                color: context.colors.textPrimary,
                fontSize: 24,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionKey(
    IconData icon,
    VoidCallback onTap, {
    Color? color,
    double size = 24,
  }) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 64,
          height: 64,
          child: Center(
            child: Icon(icon, color: color ?? context.colors.textPrimary, size: size),
          ),
        ),
      ),
    );
  }
}
