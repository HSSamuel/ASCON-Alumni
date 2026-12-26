import 'dart:async';
import 'package:flutter/material.dart';
import 'package:ascon_mobile/config/theme.dart';

class WelcomeDialog extends StatefulWidget {
  final String userName;
  final FutureOr<void> Function()? onGetStarted;

  const WelcomeDialog({
    super.key,
    required this.userName,
    this.onGetStarted,
  });

  @override
  State<WelcomeDialog> createState() => _WelcomeDialogState();
}

class _WelcomeDialogState extends State<WelcomeDialog> {
  static const Color _deepEmerald = Color(0xFF0B3521);
  static const Color _brandEmerald = Color(0xFF1B5E3A);
  static const Color _brightEmerald = Color(0xFF257048);
  static const Color _champagneGold = Color(0xFFE6C367);

  bool _isProcessing = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = Theme.of(context).cardColor;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final bodyColor = isDark ? const Color(0xFFD1D5DB) : const Color(0xFF334155);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final letterSurface =
        isDark ? const Color(0xFF1F2A26) : const Color(0xFFF6F8F7);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final accentColor = isDark ? const Color(0xFF34D399) : _brandEmerald;

    final cleanName = widget.userName.trim();
    final salutation = cleanName.isNotEmpty && cleanName != "Alumni"
        ? '"Dear $cleanName,'
        : '"Dear Esteemed Alumnus,';

    final bodyStyle = AppFonts.body(
      fontSize: 13.5,
      height: 1.45,
      color: bodyColor,
    );

    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 410),
          child: Container(
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.1)
                    : Colors.black.withValues(alpha: 0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.18),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(23),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 1. COMPACT EXECUTIVE EMERALD HEADER
                    Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          colors: [_deepEmerald, _brandEmerald, _brightEmerald],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            top: -36,
                            right: -28,
                            child: Container(
                              width: 130,
                              height: 130,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: RadialGradient(
                                  colors: [
                                    _champagneGold.withValues(alpha: 0.22),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                            child: Column(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2.5),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color:
                                          _champagneGold.withValues(alpha: 0.7),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                    ),
                                    child: ClipOval(
                                      child: Image.asset(
                                        'assets/logo.png',
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Icon(
                                          Icons.school_rounded,
                                          color: _brandEmerald,
                                          size: 26,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  "OFFICIAL WELCOME",
                                  style: AppFonts.text(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.4,
                                    color: _champagneGold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  "Welcome to the ASCON Alumni Community",
                                  textAlign: TextAlign.center,
                                  style: AppFonts.display(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    height: 1.22,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // 2. UNIFIED EDITORIAL LETTER + DG SIGNATURE
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(15, 14, 15, 14),
                            decoration: BoxDecoration(
                              color: letterSurface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: borderColor),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.format_quote_rounded,
                                      size: 18,
                                      color: accentColor.withValues(alpha: 0.7),
                                    ),
                                    const SizedBox(width: 4),
                                    Expanded(
                                      child: Text(
                                        salutation,
                                        style: AppFonts.body(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          fontStyle: FontStyle.italic,
                                          color: textColor,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "Welcome to the ASCON Alumni Community — a platform created to reconnect, engage and strengthen the enduring bond of the ASCON family.",
                                  textAlign: TextAlign.start,
                                  style: bodyStyle,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  "Together, we will build meaningful networks, share knowledge and continue advancing excellence in public service and leadership.",
                                  textAlign: TextAlign.start,
                                  style: bodyStyle,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Welcome home to ASCON!"',
                                  textAlign: TextAlign.start,
                                  style: bodyStyle.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: accentColor,
                                  ),
                                ),

                                Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 12),
                                  child: Divider(height: 1, color: borderColor),
                                ),

                                // Attached DG Signatory
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          colors: [
                                            _champagneGold,
                                            Color(0xFFD97706),
                                          ],
                                        ),
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.all(1.5),
                                        decoration: BoxDecoration(
                                          color: letterSurface,
                                          shape: BoxShape.circle,
                                        ),
                                        child: ClipOval(
                                          child: Image.asset(
                                            'assets/ascondg.jpg',
                                            width: 40,
                                            height: 40,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                Container(
                                              width: 40,
                                              height: 40,
                                              color: _brandEmerald
                                                  .withValues(alpha: 0.15),
                                              child: Icon(
                                                Icons.person_rounded,
                                                color: accentColor,
                                                size: 22,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            "Mrs. Funke Adepoju Olayomi, Ph.D",
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppFonts.display(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              height: 1.2,
                                              color: textColor,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            "Director General, ASCON",
                                            style: AppFonts.body(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: subTextColor,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),

                          // 3. CTA BUTTON (WITH DOUBLE-TAP LOCK)
                          SizedBox(
                            width: double.infinity,
                            height: 46,
                            child: ElevatedButton(
                              onPressed: _isProcessing
                                  ? null
                                  : () async {
                                      setState(() => _isProcessing = true);
                                      try {
                                        if (widget.onGetStarted != null) {
                                          await widget.onGetStarted!();
                                        }
                                      } finally {
                                        if (mounted) {
                                          setState(() => _isProcessing = false);
                                        }
                                      }
                                    },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _brandEmerald,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: _isProcessing
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(
                                        color: Colors.white,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          "Get Started",
                                          style: AppFonts.display(
                                            fontWeight: FontWeight.w800,
                                            fontSize: 15,
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        const Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 18,
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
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