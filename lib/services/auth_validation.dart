class AuthInputValidator {
  const AuthInputValidator._();

  static String? validateEmail(String email) {
    final value = email.trim();
    final at = value.indexOf('@');
    final lastAt = value.lastIndexOf('@');
    if (value.isEmpty ||
        at <= 0 ||
        at != lastAt ||
        at >= value.length - 3 ||
        !value.substring(at + 1).contains('.')) {
      return 'Geçerli bir e-posta adresi yaz.';
    }
    return null;
  }

  static String? validatePassword(String password) {
    if (password.length < 8) {
      return 'Şifre en az 8 karakter olmalı.';
    }
    return null;
  }

  static String? validateRegistration({
    required String email,
    required String password,
    required String confirmation,
  }) {
    return validateEmail(email) ??
        validatePassword(password) ??
        (password != confirmation ? 'Şifreler aynı değil.' : null);
  }

  static String? validateLogin({
    required String email,
    required String password,
  }) {
    return validateEmail(email) ?? validatePassword(password);
  }
}
