/// Live strong-password breakdown matching `server/validations/auth.validation.js`
/// and `src/app/login/user/page.tsx`.
class PasswordStrength {
  const PasswordStrength({
    required this.minLength,
    required this.hasUpper,
    required this.hasLower,
    required this.hasNumber,
    required this.hasSymbol,
  });

  final bool minLength;
  final bool hasUpper;
  final bool hasLower;
  final bool hasNumber;
  final bool hasSymbol;

  bool get isStrong =>
      minLength && hasUpper && hasLower && hasNumber && hasSymbol;
}

/// Validation helpers mirroring backend Zod schemas & Next.js form checks.
class AuthValidators {
  AuthValidators._();

  static final RegExp _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final RegExp _phoneRegex = RegExp(r'^\d{10,15}$');
  static final RegExp _nameCharsRegex = RegExp(r'^[\u0600-\u06FFa-zA-Z\s]+$');
  static final RegExp _otpRegex = RegExp(r'^\d{4,6}$');

  static bool isEmailValid(String email) =>
      _emailRegex.hasMatch(email.trim());

  static bool isPhoneValid(String phone) =>
      _phoneRegex.hasMatch(phone.trim());

  static bool isFullNameValid(String name) {
    final trimmed = name.trim();
    if (trimmed.length < 5 || trimmed.length > 50) return false;
    final words = trimmed.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    if (words.length < 2) return false;
    return _nameCharsRegex.hasMatch(trimmed);
  }

  static bool isOtpValid(String otp) => _otpRegex.hasMatch(otp.trim());

  static PasswordStrength checkPassword(String password) {
    return PasswordStrength(
      minLength: password.length >= 8,
      hasUpper: RegExp(r'[A-Z]').hasMatch(password),
      hasLower: RegExp(r'[a-z]').hasMatch(password),
      hasNumber: RegExp(r'[0-9]').hasMatch(password),
      hasSymbol: RegExp(r'[^A-Za-z0-9]').hasMatch(password),
    );
  }

  static bool isPasswordStrong(String password) =>
      checkPassword(password).isStrong;
}
