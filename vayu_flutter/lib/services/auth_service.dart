import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthOutcome {
  final bool success;
  final bool requiresEmailVerification;
  final String? message;

  const AuthOutcome({
    required this.success,
    this.requiresEmailVerification = false,
    this.message,
  });
}

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  static const String authRedirectUrl = 'vayu://auth-callback';
  static final RegExp _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

  /// Validates email format including a real domain TLD (e.g. rejects `@gmail`).
  static String? validateEmail(String raw) {
    final val = raw.trim();
    if (val.isEmpty) return 'Enter your email address';
    if (!_emailRegex.hasMatch(val)) {
      return 'Enter a valid email address (e.g. name@gmail.com)';
    }
    return null;
  }

  bool _initialized = false;

  bool get isConfigured => _initialized;

  bool get isSignedIn =>
      _initialized && Supabase.instance.client.auth.currentSession != null;

  User? get currentUser =>
      _initialized ? Supabase.instance.client.auth.currentUser : null;

  String get displayName {
    final user = currentUser;
    if (user == null) return 'there';
    final metaName = (user.userMetadata?['full_name'] ??
            user.userMetadata?['name'] ??
            '')
        .toString()
        .trim();
    if (metaName.isNotEmpty) return metaName;
    final email = user.email ?? '';
    if (email.contains('@')) {
      return email.split('@').first;
    }
    return 'there';
  }

  String get email => currentUser?.email ?? '';

  /// Stable per-account identifier used to scope persisted user data locally.
  String get storageUserKey {
    final user = currentUser;
    if (user == null) return 'guest';
    final mail = (user.email ?? '').trim().toLowerCase();
    if (mail.isNotEmpty) return mail;
    return user.id;
  }

  Stream<AuthState> get onAuthStateChange => _initialized
      ? Supabase.instance.client.auth.onAuthStateChange
      : const Stream<AuthState>.empty();

  Future<void> init() async {
    if (_initialized) return;

    final dotenvUrl = dotenv.isInitialized
        ? (dotenv.env['SUPABASE_URL'] ?? '').trim()
        : '';
    const defineUrl = String.fromEnvironment('SUPABASE_URL');
    final url = dotenvUrl.isNotEmpty ? dotenvUrl : defineUrl.trim();

    final dotenvKey = dotenv.isInitialized
        ? (dotenv.env['SUPABASE_PUBLISHABLE_KEY'] ??
                dotenv.env['SUPABASE_ANON_KEY'] ??
                '')
            .trim()
        : '';
    const definePubKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
    const defineAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    final key = dotenvKey.isNotEmpty
        ? dotenvKey
        : (definePubKey.trim().isNotEmpty
            ? definePubKey.trim()
            : defineAnonKey.trim());

    final validUrl = url.startsWith('https://') &&
        !url.contains('your-project') &&
        !url.contains('YOUR_SUPABASE');
    final validKey = key.isNotEmpty && !key.contains('YOUR_SUPABASE');

    if (!validUrl || !validKey) {
      return;
    }

    try {
      await Supabase.initialize(url: url, publishableKey: key);
      _initialized = true;
    } catch (_) {
      _initialized = false;
    }
  }

  Future<AuthOutcome> signIn({
    required String email,
    required String password,
  }) async {
    if (!_initialized) {
      return const AuthOutcome(
        success: false,
        message: 'Account service is not configured yet.',
      );
    }

    try {
      final res = await Supabase.instance.client.auth.signInWithPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      if (res.session != null) {
        return const AuthOutcome(success: true);
      }
      return const AuthOutcome(
        success: false,
        message: 'Could not start a session. Please try again.',
      );
    } on AuthException catch (e) {
      final lower = e.message.toLowerCase();
      if (lower.contains('email not confirmed')) {
        return const AuthOutcome(
          success: false,
          requiresEmailVerification: true,
          message:
              'Email not verified yet. Tap the verification link in your inbox or resend below.',
        );
      }
      if (lower.contains('invalid login credentials')) {
        return const AuthOutcome(
          success: false,
          message:
              'Invalid email or password. Check your full email (e.g. @gmail.com) and password.',
        );
      }
      return AuthOutcome(success: false, message: e.message);
    } catch (_) {
      return const AuthOutcome(
        success: false,
        message: 'Unable to sign in right now. Please check your connection.',
      );
    }
  }

  Future<AuthOutcome> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    if (!_initialized) {
      return const AuthOutcome(
        success: false,
        message: 'Account service is not configured yet.',
      );
    }

    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: email.trim().toLowerCase(),
        password: password,
        emailRedirectTo: kIsWeb ? Uri.base.origin : authRedirectUrl,
        data: fullName.trim().isNotEmpty
            ? <String, dynamic>{'full_name': fullName.trim()}
            : null,
      );

      if (res.session != null) {
        return const AuthOutcome(success: true);
      }
      if (res.user != null) {
        return const AuthOutcome(
          success: true,
          requiresEmailVerification: true,
          message:
              'Verification link sent to your email. Please verify and sign in.',
        );
      }
      return const AuthOutcome(
        success: false,
        message: 'Could not create account. Please try again.',
      );
    } on AuthException catch (e) {
      return AuthOutcome(success: false, message: e.message);
    } catch (_) {
      return const AuthOutcome(
        success: false,
        message: 'Unable to sign up right now. Please check your connection.',
      );
    }
  }

  Future<AuthOutcome> resendVerificationEmail({required String email}) async {
    if (!_initialized) {
      return const AuthOutcome(
        success: false,
        message: 'Account service is not configured yet.',
      );
    }

    try {
      await Supabase.instance.client.auth.resend(
        type: OtpType.signup,
        email: email.trim().toLowerCase(),
        emailRedirectTo: kIsWeb ? Uri.base.origin : authRedirectUrl,
      );
      return const AuthOutcome(
        success: true,
        requiresEmailVerification: true,
        message: 'New verification link sent. Please check your inbox or spam.',
      );
    } on AuthException catch (e) {
      return AuthOutcome(success: false, message: e.message);
    } catch (_) {
      return const AuthOutcome(
        success: false,
        message: 'Could not resend verification email right now.',
      );
    }
  }

  Future<AuthOutcome> resetPassword({required String email}) async {
    if (!_initialized) {
      return const AuthOutcome(
        success: false,
        message: 'Account service is not configured yet.',
      );
    }

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email.trim().toLowerCase(),
        redirectTo: kIsWeb ? Uri.base.origin : authRedirectUrl,
      );
      return const AuthOutcome(
        success: true,
        message: 'Password reset link sent to your email.',
      );
    } on AuthException catch (e) {
      return AuthOutcome(success: false, message: e.message);
    } catch (_) {
      return const AuthOutcome(
        success: false,
        message: 'Could not send reset email right now.',
      );
    }
  }

  Future<void> signOut() async {
    if (!_initialized) return;
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {}
  }
}
