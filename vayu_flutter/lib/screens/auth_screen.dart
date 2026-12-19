import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/auth_service.dart';
import '../theme/vayu_theme.dart';
import '../widgets/vayu_orb.dart';

class AuthScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  final VoidCallback onBack;
  final VoidCallback onAuthenticated;

  const AuthScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
    required this.onBack,
    required this.onAuthenticated,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _needsVerification = false;
  String? _statusMessage;
  bool _isError = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isLoading) return;
    if (!_formKey.currentState!.validate()) return;

    HapticFeedback.mediumImpact();
    setState(() {
      _isLoading = true;
      _statusMessage = null;
      _isError = false;
    });

    final outcome = _isSignUp
        ? await AuthService.instance.signUp(
            fullName: _nameCtrl.text,
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
          )
        : await AuthService.instance.signIn(
            email: _emailCtrl.text,
            password: _passwordCtrl.text,
          );

    if (!mounted) return;

    if (outcome.success && !outcome.requiresEmailVerification) {
      setState(() => _isLoading = false);
      widget.onAuthenticated();
      return;
    }

    setState(() {
      _isLoading = false;
      _statusMessage = outcome.message;
      _isError = !outcome.success;
      _needsVerification = outcome.requiresEmailVerification;
      if (outcome.requiresEmailVerification) {
        _isSignUp = false;
      }
    });
  }

  Future<void> _handleResendVerification() async {
    final err = AuthService.validateEmail(_emailCtrl.text);
    if (err != null) {
      setState(() {
        _isError = true;
        _statusMessage = err;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _statusMessage = null;
    });

    final outcome = await AuthService.instance.resendVerificationEmail(
      email: _emailCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _isError = !outcome.success;
      _statusMessage = outcome.message;
    });
  }

  Future<void> _handleForgotPassword() async {
    final err = AuthService.validateEmail(_emailCtrl.text);
    if (err != null) {
      setState(() {
        _isError = true;
        _statusMessage = err;
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _statusMessage = null;
    });

    final outcome = await AuthService.instance.resetPassword(
      email: _emailCtrl.text,
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _isError = !outcome.success;
      _statusMessage = outcome.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final bg = isDark ? VayuColors.darkBg : VayuColors.lightBg;
    final surface = isDark ? VayuColors.darkSurface : VayuColors.lightSurface;
    final border = isDark ? VayuColors.darkBorder : VayuColors.lightBorder;
    final accent = isDark ? VayuColors.darkAccent : VayuColors.lightAccent;
    final muted = isDark ? VayuColors.darkMuted : VayuColors.lightMuted;
    final text = isDark ? VayuColors.darkText : VayuColors.lightText;

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'Back',
                    onPressed: widget.onBack,
                    style: IconButton.styleFrom(
                      backgroundColor: surface,
                      side: BorderSide(color: border),
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Switch Theme',
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      widget.onToggleTheme();
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: surface,
                      side: BorderSide(color: border),
                    ),
                    icon: Icon(
                      isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: 19,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Center(
                child: VayuOrb(
                  state: _isLoading ? AiOrbState.thinking : AiOrbState.ready,
                  size: 96,
                  isDark: isDark,
                  showShadow: false,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _isSignUp ? 'Create Account' : 'Welcome Back',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _isSignUp
                    ? 'Sign up to sync your V.A.Y.U companion'
                    : 'Sign in to continue with V.A.Y.U',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: muted),
              ),
              const SizedBox(height: 22),

              // Segmented Switch: Sign In | Sign Up
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    _AuthModeTab(
                      label: 'Sign In',
                      active: !_isSignUp,
                      accent: accent,
                      text: text,
                      onTap: () => setState(() {
                        _isSignUp = false;
                        _statusMessage = null;
                      }),
                    ),
                    _AuthModeTab(
                      label: 'Sign Up',
                      active: _isSignUp,
                      accent: accent,
                      text: text,
                      onTap: () => setState(() {
                        _isSignUp = true;
                        _statusMessage = null;
                      }),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              Container(
                padding: const EdgeInsets.all(20),
                decoration: VayuDecorations.card(isDark, radius: 24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (!AuthService.instance.isConfigured)
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: VayuColors.peach.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            'Account service setup is pending. Please try again later.',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ),
                      if (_isSignUp) ...[
                        TextFormField(
                          controller: _nameCtrl,
                          textInputAction: TextInputAction.next,
                          textCapitalization: TextCapitalization.words,
                          decoration: _fieldDecoration(
                            label: 'Full Name',
                            icon: Icons.person_outline_rounded,
                            border: border,
                          ),
                          validator: (v) {
                            if (_isSignUp && (v == null || v.trim().length < 2)) {
                              return 'Please enter your name';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                      ],
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        decoration: _fieldDecoration(
                          label: 'Email Address',
                          icon: Icons.mail_outline_rounded,
                          border: border,
                        ),
                        validator: (v) => AuthService.validateEmail(v ?? ''),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _passwordCtrl,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        decoration: _fieldDecoration(
                          label: 'Password',
                          icon: Icons.lock_outline_rounded,
                          border: border,
                          suffix: IconButton(
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 19,
                              color: muted,
                            ),
                          ),
                        ),
                        validator: (v) {
                          if ((v ?? '').length < 6) {
                            return 'Password must be at least 6 characters';
                          }
                          return null;
                        },
                      ),
                      if (!_isSignUp)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _isLoading ? null : _handleForgotPassword,
                            child: Text(
                              'Forgot password?',
                              style: TextStyle(fontSize: 12.5, color: accent),
                            ),
                          ),
                        )
                      else
                        const SizedBox(height: 14),
                      if (_statusMessage != null) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: (_isError ? VayuColors.pink : accent)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _statusMessage!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: _isError ? VayuColors.pink : accent,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (_needsVerification) ...[
                                const SizedBox(height: 6),
                                GestureDetector(
                                  onTap: _isLoading
                                      ? null
                                      : _handleResendVerification,
                                  child: Text(
                                    'Resend verification email',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: accent,
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                      SizedBox(
                        height: 52,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: VayuColors.buttonGradient,
                            borderRadius: BorderRadius.circular(26),
                            boxShadow: [
                              BoxShadow(
                                color: VayuColors.lavender.withValues(alpha: 0.25),
                                blurRadius: 16,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(26),
                              ),
                            ),
                            onPressed: _isLoading ? null : _submit,
                            child: _isLoading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _isSignUp ? 'Create Account' : 'Sign In',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    required Color border,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 19),
      suffixIcon: suffix,
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: border),
      ),
    );
  }
}

class _AuthModeTab extends StatelessWidget {
  final String label;
  final bool active;
  final Color accent;
  final Color text;
  final VoidCallback onTap;

  const _AuthModeTab({
    required this.label,
    required this.active,
    required this.accent,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: active ? accent : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : text,
            ),
          ),
        ),
      ),
    );
  }
}
