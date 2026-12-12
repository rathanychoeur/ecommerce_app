import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/validators.dart';
import '../../providers/auth_providers.dart';
import '../../providers/supabase_providers.dart';
import '../../shared/widgets/animated_entrance.dart';
import '../../shared/widgets/app_feedback.dart';
import '../../shared/widgets/genz_backgrounds.dart';
import '../../shared/widgets/google_auth_button.dart';
import '../../shared/widgets/smart_back_button.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.adminOnly = false});

  final bool adminOnly;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  bool _googleLoading = false;
  late bool _adminPortalMode;

  @override
  void initState() {
    super.initState();
    _adminPortalMode = widget.adminOnly;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _submitting = true);
    try {
      await ref.read(authRepositoryProvider).signIn(
            email: _emailController.text,
            password: _passwordController.text,
          );
      ref.invalidate(currentProfileProvider);
      final profile = await ref.read(authRepositoryProvider).fetchCurrentProfile();
      if (!mounted) return;
      if (_adminPortalMode) {
        if (profile?.isStaffOrAdmin == true) {
          context.go('/admin');
        } else {
          await ref.read(authRepositoryProvider).signOut();
          if (!mounted) return;
          AppSnackbars.showError(
            context,
            'Staff, Manager, or Administrator permissions are required for the Admin Console.',
          );
        }
      } else {
        context.go('/home');
      }
    } catch (e) {
      if (mounted) AppSnackbars.showError(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _signInWithGoogle() async {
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
    final isAdminUi = _adminPortalMode;
    final theme = Theme.of(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: widget.adminOnly
            ? null
            : SmartBackButton(
                fallbackRoute: '/home',
                color: (isAdminUi || theme.brightness == Brightness.dark)
                    ? Colors.white
                    : const Color(0xFF0F172A),
              ),
        actions: [
          if (!widget.adminOnly)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: SegmentedButton<bool>(
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: WidgetStatePropertyAll(
                    isAdminUi
                        ? Colors.white.withValues(alpha: 0.14)
                        : (theme.brightness == Brightness.dark
                            ? const Color(0xFF1E293B).withValues(alpha: 0.92)
                            : Colors.white.withValues(alpha: 0.85)),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: false,
                    label: Text('Shopper', style: TextStyle(fontSize: 12)),
                    icon: Icon(Icons.shopping_bag_outlined, size: 15),
                  ),
                  ButtonSegment(
                    value: true,
                    label: Text('Admin', style: TextStyle(fontSize: 12)),
                    icon: Icon(Icons.admin_panel_settings_outlined, size: 15),
                  ),
                ],
                selected: {_adminPortalMode},
                onSelectionChanged: (s) =>
                    setState(() => _adminPortalMode = s.first),
              ),
            ),
        ],
      ),
      body: GenZAnimatedBackdrop(
        darkCyber: isAdminUi,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 360),
                      switchInCurve: Curves.easeOutCubic,
                      child: GenZHeroArtwork(
                        key: ValueKey('hero-$isAdminUi'),
                        assetPath: isAdminUi
                            ? 'assets/images/genz_admin_portal.jpg'
                            : 'assets/images/genz_signin_hero.jpg',
                        badgeText: isAdminUi
                            ? 'EXECUTIVE ADMIN PORTAL'
                            : 'AURASTORE • GEN-Z DROP',
                        title: isAdminUi
                            ? 'Command & Analytics'
                            : 'Welcome Back, Legend',
                        subtitle: isAdminUi
                            ? 'Sign in with your administrator credentials to manage products, KHQR, coins & orders.'
                            : 'Sign in to claim free Aura Coins, track orders & unlock instant KHQR checkout.',
                        darkCyber: isAdminUi,
                        height: 176,
                      ),
                    ),
                    const SizedBox(height: 16),
                    AnimatedEntrance(
                      delayMs: 80,
                      child: GlassmorphicSurface(
                        dark: isAdminUi,
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      gradient: isAdminUi
                                          ? const LinearGradient(
                                              colors: [
                                                Color(0xFF06B6D4),
                                                Color(0xFF3B82F6),
                                              ],
                                            )
                                          : AppTheme.commerceGradient,
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      isAdminUi
                                          ? Icons.shield_outlined
                                          : Icons.bolt_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          isAdminUi
                                              ? 'Admin Authentication'
                                              : 'Sign In to Your Vibe',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.w900,
                                            color: isAdminUi
                                                ? Colors.white
                                                : theme.colorScheme.onSurface,
                                          ),
                                        ),
                                        Text(
                                          isAdminUi
                                              ? 'Protected role-verified access'
                                              : 'Sync cart, coins & wishlist',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: isAdminUi
                                                ? Colors.white70
                                                : theme.colorScheme
                                                    .onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 20),
                              TextFormField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                style: TextStyle(
                                  color: isAdminUi ? Colors.white : null,
                                ),
                                decoration: InputDecoration(
                                  labelText: 'Email Address',
                                  prefixIcon: const Icon(Icons.email_outlined),
                                  fillColor: isAdminUi
                                      ? const Color(0xFF1E293B)
                                      : (theme.brightness == Brightness.dark
                                          ? const Color(0xFF1E293B)
                                          : Colors.white),
                                ),
                                validator: AppValidators.email,
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscure,
                                autofillHints: const [AutofillHints.password],
                                style: TextStyle(
                                  color: isAdminUi ? Colors.white : null,
                                ),
                                decoration: InputDecoration(
                                  labelText: 'Password',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  fillColor: isAdminUi
                                      ? const Color(0xFF1E293B)
                                      : (theme.brightness == Brightness.dark
                                          ? const Color(0xFF1E293B)
                                          : Colors.white),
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
                                validator: (v) =>
                                    AppValidators.requiredField(v, 'Password'),
                                onFieldSubmitted: (_) => _submit(),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  if (isAdminUi)
                                    Text(
                                      'Admin Role Required',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: const Color(0xFF38BDF8),
                                        fontWeight: FontWeight.w700,
                                      ),
                                    )
                                  else
                                    const SizedBox.shrink(),
                                  TextButton(
                                    onPressed: () =>
                                        context.push('/forgot-password'),
                                    child: Text(
                                      'Forgot Password?',
                                      style: TextStyle(
                                        color: isAdminUi
                                            ? const Color(0xFF38BDF8)
                                            : AppTheme.accentColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Container(
                                decoration: BoxDecoration(
                                  gradient: isAdminUi
                                      ? const LinearGradient(
                                          colors: [
                                            Color(0xFF06B6D4),
                                            Color(0xFF2563EB),
                                          ],
                                        )
                                      : AppTheme.commerceGradient,
                                  borderRadius: BorderRadius.circular(14),
                                  boxShadow: [
                                    BoxShadow(
                                      color: (isAdminUi
                                              ? const Color(0xFF06B6D4)
                                              : AppTheme.accentColor)
                                          .withValues(alpha: 0.35),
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
                                      : Text(
                                          isAdminUi
                                              ? 'Enter Admin Console'
                                              : 'Sign In Now',
                                        ),
                                ),
                              ),
                              if (!isAdminUi) ...[
                                const SizedBox(height: 16),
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
                                const SizedBox(height: 14),
                                GoogleAuthButton(
                                  loading: _googleLoading,
                                  onPressed: _signInWithGoogle,
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Text("Don't have an account?"),
                                    TextButton(
                                      onPressed: () =>
                                          context.push('/register'),
                                      child: const Text(
                                        'Create Account',
                                        style: TextStyle(
                                          color: AppTheme.accentColor,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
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
