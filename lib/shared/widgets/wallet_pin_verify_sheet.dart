import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';

/// Opens a full-featured, app-themed 6-digit Wallet PIN verification popup modal
/// matching the Store's coral-orange & navy palette with a custom numeric keypad.
/// Returns the entered 6-digit PIN string, or `null` if cancelled.
Future<String?> showWalletPinVerifyPopup(
  BuildContext context, {
  required String amountLabel,
  required String balanceLabel,
  VoidCallback? onForgotPin,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => WalletPinVerifySheet(
      amountLabel: amountLabel,
      balanceLabel: balanceLabel,
      onForgotPin: onForgotPin,
    ),
  );
}

class WalletPinVerifySheet extends StatefulWidget {
  const WalletPinVerifySheet({
    super.key,
    required this.amountLabel,
    required this.balanceLabel,
    this.onForgotPin,
  });

  final String amountLabel;
  final String balanceLabel;
  final VoidCallback? onForgotPin;

  @override
  State<WalletPinVerifySheet> createState() => _WalletPinVerifySheetState();
}

class _WalletPinVerifySheetState extends State<WalletPinVerifySheet> {
  static const int _pinLength = 6;
  String _pin = '';
  bool _obscure = true;

  void _onDigit(String digit) {
    if (_pin.length >= _pinLength) return;
    HapticFeedback.lightImpact();
    setState(() => _pin += digit);
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    HapticFeedback.selectionClick();
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canConfirm = _pin.length == _pinLength;

    final surfaceBg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final keypadAreaBg = isDark
        ? const Color(0xFF1E293B)
        : AppTheme.accentColor.withValues(alpha: 0.1);
    final keyBg = isDark
        ? AppTheme.accentColor.withValues(alpha: 0.72)
        : AppTheme.accentColor.withValues(alpha: 0.78);

    return Container(
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Header Row (< Back + Title + Length Switcher)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 14, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Cancel',
                  onPressed: () => Navigator.of(context).pop(null),
                  icon: const Icon(Icons.chevron_left_rounded, size: 28),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.accentColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.verified_user_rounded,
                        size: 14,
                        color: AppTheme.accentColor,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Pay ${widget.amountLabel}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.accentColor,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                const SizedBox(width: 40),
              ],
            ),
          ),

          // Main PIN Prompt + Boxes + Confirm CTA
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
            child: Column(
              children: [
                Text(
                  'Enter 6-Digit Wallet PIN',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Wallet Balance: ${widget.balanceLabel}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 20),

                // 6-Digit Responsive PIN Boxes Row
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 336),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_pinLength, (index) {
                      final filled = index < _pin.length;
                      final isCurrent = index == _pin.length;

                      return Expanded(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          height: 54,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: filled
                                ? AppTheme.accentColor.withValues(alpha: 0.05)
                                : surfaceBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: (isCurrent || filled)
                                  ? AppTheme.accentColor
                                  : AppTheme.accentColor
                                      .withValues(alpha: 0.3),
                              width: isCurrent ? 2 : 1.2,
                            ),
                            boxShadow: isCurrent
                                ? [
                                    BoxShadow(
                                      color: AppTheme.accentColor
                                          .withValues(alpha: 0.16),
                                      blurRadius: 8,
                                      offset: const Offset(0, 2),
                                    ),
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: filled
                                ? (_obscure
                                    ? Container(
                                        width: 10,
                                        height: 10,
                                        decoration: const BoxDecoration(
                                          color: AppTheme.accentColor,
                                          shape: BoxShape.circle,
                                        ),
                                      )
                                    : Text(
                                        _pin[index],
                                        style: const TextStyle(
                                          fontSize: 21,
                                          fontWeight: FontWeight.w900,
                                          color: AppTheme.accentColor,
                                        ),
                                      ))
                                : (isCurrent
                                    ? Container(
                                        width: 2,
                                        height: 22,
                                        color: AppTheme.accentColor,
                                      )
                                    : const SizedBox.shrink()),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 22),

                // App Gradient Confirm Button
                Container(
                  width: double.infinity,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: canConfirm
                        ? AppTheme.commerceGradient
                        : LinearGradient(
                            colors: [
                              Colors.grey.shade400,
                              Colors.grey.shade400,
                            ],
                          ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: canConfirm
                        ? [
                            BoxShadow(
                              color:
                                  AppTheme.accentColor.withValues(alpha: 0.32),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ]
                        : null,
                  ),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: canConfirm
                        ? () => Navigator.of(context).pop(_pin)
                        : null,
                    child: const Text(
                      'Confirm',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop(null);
                    widget.onForgotPin?.call();
                  },
                  child: const Text(
                    'Forgot PIN?',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primarySeed,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Custom Built-in Numeric Keypad (App-themed!)
          Container(
            color: keypadAreaBg,
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 16),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  for (final row in const [
                    [('1', ''), ('2', 'ABC'), ('3', 'DEF')],
                    [('4', 'GHI'), ('5', 'JKL'), ('6', 'MNO')],
                    [('7', 'PQRS'), ('8', 'TUV'), ('9', 'WXYZ')],
                  ]) ...[
                    Row(
                      children: [
                        for (final item in row)
                          _KeypadNumberButton(
                            digit: item.$1,
                            letters: item.$2,
                            color: keyBg,
                            onTap: () => _onDigit(item.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: IconButton(
                          tooltip: _obscure ? 'Show PIN' : 'Hide PIN',
                          onPressed: () =>
                              setState(() => _obscure = !_obscure),
                          icon: Icon(
                            _obscure
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                            color: AppTheme.accentColor,
                            size: 24,
                          ),
                        ),
                      ),
                      _KeypadNumberButton(
                        digit: '0',
                        letters: '',
                        color: keyBg,
                        onTap: () => _onDigit('0'),
                      ),
                      Expanded(
                        child: IconButton(
                          tooltip: 'Backspace',
                          onPressed: _onBackspace,
                          icon: const Icon(
                            Icons.backspace_outlined,
                            color: AppTheme.accentColor,
                            size: 22,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KeypadNumberButton extends StatelessWidget {
  const _KeypadNumberButton({
    required this.digit,
    required this.letters,
    required this.color,
    required this.onTap,
  });

  final String digit;
  final String letters;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: SizedBox(
              height: 50,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    digit,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      height: 1.05,
                    ),
                  ),
                  if (letters.isNotEmpty)
                    Text(
                      letters,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.88),
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
