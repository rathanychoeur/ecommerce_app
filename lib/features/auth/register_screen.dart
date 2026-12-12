import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../models/coin_models.dart';
import '../../providers/auth_providers.dart';
import '../../providers/customer_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/genz_backgrounds.dart';
import '../../shared/widgets/google_auth_button.dart';
import '../../shared/widgets/smart_back_button.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  bool _googleLoading = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  double get _passwordStrength {
    final p = _passwordController.text;
    if (p.isEmpty) return 0;
    double score = 0;
    if (p.length >= 8) score += 0.4;
    if (RegExp(r'[A-Z]').hasMatch(p)) score += 0.2;
    if (RegExp(r'[0-9]').hasMatch(p)) score += 0.2;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) score += 0.2;
    return score.clamp(0.0, 1.0);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      final res = await ref.read(authRepositoryProvider).signUp(
            email: _emailController.text,
            password: _passwordController.text,
            fullName: _nameController.text,
            phone: _phoneController.text,
          );
      ref.invalidate(currentProfileProvider);
      if (!mounted) return;
      if (res.session != null) {
        AppSnackbars.showSuccess(
          context,
          'Welcome to AuraStore! Tap Coins in Home to claim your free bonus!',
        );
        context.go('/home');
      } else {
        AppSnackbars.showSuccess(
          context,
          'Registration submitted. Please verify your email before signing in.',
        );
        context.go('/login');
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _signUpWithGoogle() async {
    setState(() => _googleLoading = true);
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings =
        ref.watch(storeSettingsProvider).asData?.value ?? const StoreSettingsModel();
    final strength = _passwordStrength;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: const SmartBackButton(fallbackRoute: '/login'),
        title: const Text(
          'Create Account',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: GenZAnimatedBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    GenZHeroArtwork(
                      assetPath: 'assets/images/genz_signup_welcome.jpg',
                      badgeText: settings.welcomeBonusEnabled &&
                              settings.welcomeBonusCoins > 0
                          ? '+${settings.welcomeBonusCoins} FREE COINS INSIDE'
                          : 'NEW MEMBER PERKS',
                      title: 'Join the Aura Club',
                      subtitle:
                          'Create your free profile to unlock welcome bonus coins, festival drops & exclusive deals.',
                      height: 170,
                    ),
                    const SizedBox(height: 16),
                    AnimatedEntrance(
                      delayMs: 80,
                      child: GlassmorphicSurface(
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (settings.welcomeBonusEnabled &&
                                  settings.welcomeBonusCoins > 0) ...[
                                Container(
                                  padding: const EdgeInsets.all(11),
                                  decoration: BoxDecoration(
                                    gradient: AppTheme.goldGradient,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.monetization_on_rounded,
                                          color: Color(0xFF78350F), size: 22),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Claim +${settings.welcomeBonusCoins} Free Aura Coins right after sign up!',
                                          style: const TextStyle(
                                            color: Color(0xFF451A03),
                                            fontWeight: FontWeight.w900,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                              TextFormField(
                                controller: _nameController,
                                textCapitalization: TextCapitalization.words,
                                decoration: InputDecoration(
                                  labelText: 'Full Name',
                                  prefixIcon: const Icon(Icons.person_outline),
                                  fillColor: theme.brightness == Brightness.dark
                                      ? const Color(0xFF1E293B)
                                      : Colors.white,
                                ),
                                validator: (v) =>
                                    AppValidators.requiredField(v, 'Full name'),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                decoration: InputDecoration(
                                  labelText: 'Phone Number (optional)',
                                  prefixIcon: const Icon(Icons.phone_outlined),
                                  fillColor: theme.brightness == Brightness.dark
                                      ? const Color(0xFF1E293B)
                                      : Colors.white,
                                ),
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                decoration: InputDecoration(
                                  labelText: 'Email Address',
                                  prefixIcon: const Icon(Icons.email_outlined),
                                  fillColor: theme.brightness == Brightness.dark
                                      ? const Color(0xFF1E293B)
                                      : Colors.white,
                                ),
                                validator: AppValidators.email,
                              ),
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscure,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  labelText: 'Password (min 8 chars)',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  fillColor: theme.brightness == Brightness.dark
                                      ? const Color(0xFF1E293B)
                                      : Colors.white,
                                  suffixIcon: IconButton(
                                    onPressed: () =>
                                        setState(() => _obscure = !_obscure),
                                    icon: Icon(
                                      _obscure
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                validator: AppValidators.password,
                              ),
                              if (_passwordController.text.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ClipRRect(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        child: LinearProgressIndicator(
                                          value: strength,
                                          minHeight: 5,
                                          backgroundColor: theme.brightness ==
                                                  Brightness.dark
                                              ? const Color(0xFF334155)
                                              : Colors.grey.shade200,
                                          color: strength >= 0.8
                                              ? AppTheme.successColor
                                              : strength >= 0.4
                                                  ? AppTheme.warningColor
                                                  : AppTheme.dangerColor,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      strength >= 0.8
                                          ? 'Strong'
                                          : strength >= 0.4
                                              ? 'Medium'
                                              : 'Weak',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _confirmController,
                                obscureText: _obscure,
                                decoration: InputDecoration(
                                  labelText: 'Confirm Password',
                                  prefixIcon:
                                      const Icon(Icons.lock_reset_outlined),
                                  fillColor: theme.brightness == Brightness.dark
                                      ? const Color(0xFF1E293B)
                                      : Colors.white,
                                ),
                                validator: (v) {
                                  if (v != _passwordController.text) {
                                    return 'Passwords do not match';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 20),
                              Container(
                                decoration: BoxDecoration(
                                  gradient: AppTheme.commerceGradient,
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppTheme.accentColor
                                          .withValues(alpha: 0.32),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    foregroundColor: Colors.white,
                                  ),
                                  onPressed: _submitting ? null : _submit,
                                  child: _submitting
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text(
                                          'Create Account & Unlock Rewards',
                                        ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  const Expanded(child: Divider()),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12),
                                    child: Text(
                                      'OR',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.grey.shade500,
                                      ),
                                    ),
                                  ),
                                  const Expanded(child: Divider()),
                                ],
                              ),
                              const SizedBox(height: 12),
                              GoogleAuthButton(
                                label: 'Sign up with Google',
                                loading: _googleLoading,
                                onPressed: _signUpWithGoogle,
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Text('Already have an account?'),
                                  TextButton(
                                    onPressed: () => context.go('/login'),
                                    child: const Text(
                                      'Sign In',
                                      style: TextStyle(
                                        color: AppTheme.accentColor,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
