import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:ascon_mobile/config/theme.dart';
import '../config.dart';
import '../widgets/app_selection_area.dart';

class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  static final Future<PackageInfo> _packageInfoFuture =
      PackageInfo.fromPlatform();

  static const Color _deepEmerald = Color(0xFF0B3521);
  static const Color _brandEmerald = Color(0xFF1B5E3A);
  static const Color _brightEmerald = Color(0xFF2B7A50);
  static const Color _freshMint = Color(0xFF10B981);
  static const Color _champagneGold = Color(0xFFE6C367);

  late final ScrollController _scrollController;
  bool _isScrolled = false;
  int _selectedMandateTab = 0; // 0 = Vision, 1 = Mission, 2 = Core Pillars

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController()..addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.offset > 110 && !_isScrolled) {
      setState(() => _isScrolled = true);
    } else if (_scrollController.offset <= 110 && _isScrolled) {
      setState(() => _isScrolled = false);
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    } else {
      context.go('/home');
    }
  }

  Future<void> _launchURL(String urlString) async {
    try {
      final Uri? url = Uri.tryParse(urlString);
      if (url != null && await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Could not open link on this device."),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Could not open link on this device."),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _copyToClipboard(String value, String label) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (!kIsWeb) HapticFeedback.lightImpact();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text("$label copied to clipboard"),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
    } catch (_) {}
  }

  Future<void> _shareAsconPlatform() async {
    final String shareText =
        "Connect with the Administrative Staff College of Nigeria (ASCON) Alumni community:\n${AppConfig.webAppUrl}";
    try {
      await SharePlus.instance.share(
        ShareParams(text: shareText, subject: "ASCON Alumni Network"),
      );
    } catch (_) {
      await _copyToClipboard(AppConfig.webAppUrl, "Portal link");
    }
  }

  BoxDecoration _surfaceCard({
    required bool isDark,
    required Color cardColor,
    Color? borderColorOverride,
    double radius = 20,
  }) {
    return BoxDecoration(
      color: cardColor,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColorOverride ??
            (isDark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE2E8F0)),
      ),
      boxShadow: [
        if (!isDark)
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.045),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scaffoldBg = Theme.of(context).scaffoldBackgroundColor;
    final cardColor = Theme.of(context).cardColor;
    final accentColor = isDark ? const Color(0xFF34D399) : _brandEmerald;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subTextColor = isDark ? Colors.grey[400]! : const Color(0xFF64748B);
    final subtleFill =
        isDark ? const Color(0xFF222B27) : const Color(0xFFF1F5F9);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final double topPad = MediaQuery.of(context).padding.top;

    final Widget leadershipCard = _buildDirectorGeneralCard(
      isDark: isDark,
      cardColor: cardColor,
      textColor: textColor,
      subTextColor: subTextColor,
      accentColor: accentColor,
    );

    final Widget mandateCard = _buildMandateCard(
      isDark: isDark,
      cardColor: cardColor,
      textColor: textColor,
      subTextColor: subTextColor,
      subtleFill: subtleFill,
      borderColor: borderColor,
      accentColor: accentColor,
    );

    final Widget contactCard = _buildContactCard(
      isDark: isDark,
      cardColor: cardColor,
      textColor: textColor,
      subTextColor: subTextColor,
      subtleFill: subtleFill,
      borderColor: borderColor,
      accentColor: accentColor,
    );

    final Widget socialCard = _buildSocialAndWebsiteCard(
      isDark: isDark,
      cardColor: cardColor,
      textColor: textColor,
      subTextColor: subTextColor,
      borderColor: borderColor,
      accentColor: accentColor,
    );

    final Widget versionFooter = _buildVersionFooter(
      isDark: isDark,
      subTextColor: subTextColor,
      accentColor: accentColor,
    );

    return Scaffold(
      backgroundColor: scaffoldBg,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: _isScrolled ? cardColor : Colors.transparent,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: _isScrolled
            ? (isDark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            : SystemUiOverlayStyle.light,
        leadingWidth: 56,
        leading: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Center(
            child: _buildAppBarCircleBtn(
              icon: Icons.arrow_back_rounded,
              tooltip: "Back",
              isScrolled: _isScrolled,
              isDark: isDark,
              onTap: _handleBack,
            ),
          ),
        ),
        title: AnimatedOpacity(
          opacity: _isScrolled ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 200),
          child: Text(
            "About ASCON",
            style: AppFonts.display(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: textColor,
            ),
          ),
        ),
        actions: [
          _buildAppBarCircleBtn(
            icon: Icons.share_outlined,
            tooltip: "Share ASCON Alumni",
            isScrolled: _isScrolled,
            isDark: isDark,
            onTap: _shareAsconPlatform,
          ),
          const SizedBox(width: 10),
        ],
        bottom: _isScrolled
            ? PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Divider(height: 1, color: borderColor),
              )
            : null,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final bool isWide = constraints.maxWidth >= 880;

          return SingleChildScrollView(
            controller: _scrollController,
            child: Column(
              children: [
                _buildHeroHeader(topPad: topPad, isWide: isWide),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: isWide ? 1100 : 680,
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(
                        isWide ? 24 : 16,
                        20,
                        isWide ? 24 : 16,
                        32,
                      ),
                      child: Column(
                        children: [
                          if (isWide)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 48,
                                  child: Column(
                                    children: [
                                      leadershipCard,
                                      const SizedBox(height: 18),
                                      contactCard,
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 22),
                                Expanded(
                                  flex: 52,
                                  child: Column(
                                    children: [
                                      mandateCard,
                                      const SizedBox(height: 18),
                                      socialCard,
                                    ],
                                  ),
                                ),
                              ],
                            )
                          else ...[
                            leadershipCard,
                            const SizedBox(height: 16),
                            mandateCard,
                            const SizedBox(height: 16),
                            contactCard,
                            const SizedBox(height: 16),
                            socialCard,
                          ],
                          const SizedBox(height: 24),
                          SafeArea(top: false, child: versionFooter),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildAppBarCircleBtn({
    required IconData icon,
    required String tooltip,
    required bool isScrolled,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final Color bg = isScrolled
        ? (isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.05))
        : Colors.black.withValues(alpha: 0.25);
    final Color fg = isScrolled
        ? (isDark ? Colors.white : const Color(0xFF0F172A))
        : Colors.white;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: bg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 38,
              height: 38,
              child: Icon(icon, size: 19, color: fg),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader({required double topPad, required bool isWide}) {
    final int yearsOfImpact = (DateTime.now().year - 1973).clamp(50, 999);

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: Container(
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
              top: -50,
              right: -35,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      _champagneGold.withValues(alpha: 0.24),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -70,
              left: -35,
              child: Container(
                width: 230,
                height: 230,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.12),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              right: 24,
              bottom: 16,
              child: Icon(
                Icons.account_balance_rounded,
                size: 110,
                color: Colors.white.withValues(alpha: 0.05),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    24,
                    topPad + 56,
                    24,
                    isWide ? 34 : 28,
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _champagneGold.withValues(alpha: 0.8),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.22),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Container(
                          width: 76,
                          height: 76,
                          padding: const EdgeInsets.all(6),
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
                                size: 42,
                                color: _brandEmerald,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 4),
                        decoration: BoxDecoration(
                          color: _champagneGold.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _champagneGold.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Text(
                          "EST. 1973 • TOPO, BADAGRY",
                          style: AppFonts.text(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.3,
                            color: _champagneGold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        "Administrative Staff College of Nigeria",
                        textAlign: TextAlign.center,
                        style: AppFonts.display(
                          fontSize: isWide ? 26 : 22,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.2,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        "...the natural place for human capacity building.",
                        textAlign: TextAlign.center,
                        style: AppFonts.body(
                          fontSize: 13.5,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w500,
                          color: _champagneGold,
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Executive Heritage Stat Pills
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _buildHeroStatPill(
                            Icons.history_edu_rounded,
                            "$yearsOfImpact+ Years Legacy",
                          ),
                          _buildHeroStatPill(
                            Icons.workspace_premium_rounded,
                            "Leadership & Policy",
                          ),
                          _buildHeroStatPill(
                            Icons.public_rounded,
                            "Public Sector Hub",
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
    );
  }

  Widget _buildHeroStatPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: _champagneGold),
          const SizedBox(width: 6),
          Text(
            label,
            style: AppFonts.text(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDirectorGeneralCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCard(
        isDark: isDark,
        cardColor: cardColor,
        borderColorOverride: _champagneGold.withValues(alpha: 0.45),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                decoration: BoxDecoration(
                  color: _champagneGold.withValues(alpha: isDark ? 0.18 : 0.22),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      size: 13,
                      color: isDark ? _champagneGold : const Color(0xFFB45309),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      "OFFICE OF THE DIRECTOR-GENERAL",
                      style: AppFonts.text(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.9,
                        color:
                            isDark ? _champagneGold : const Color(0xFF92400E),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [_champagneGold, Color(0xFFD97706)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: cardColor,
                    shape: BoxShape.circle,
                  ),
                  child: ClipOval(
                    child: Image.asset(
                      'assets/ascondg.jpg',
                      width: 72,
                      height: 72,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 72,
                        height: 72,
                        color: _brandEmerald.withValues(alpha: 0.15),
                        child: Icon(
                          Icons.person_rounded,
                          size: 36,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: "Mrs. Funke Adepoju Olayomi",
                            style: AppFonts.display(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: textColor,
                              height: 1.2,
                            ),
                          ),
                          TextSpan(
                            text: ", Ph.D",
                            style: AppFonts.body(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: subTextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Director-General, ASCON",
                      style: AppFonts.text(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color:
                            isDark ? _champagneGold : const Color(0xFFB45309),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      "Leading ASCON's mission to shape the future of public service in Nigeria.",
                      style: AppFonts.text(
                        fontSize: 12,
                        color: subTextColor,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AppSelectionArea(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.12 : 0.06),
                borderRadius: const BorderRadius.horizontal(
                  right: Radius.circular(14),
                ),
                border: Border(
                  left: BorderSide(color: accentColor, width: 3.5),
                ),
              ),
              child: Text(
                "\"Our mission is clear: we are building a more effective, responsive, and forward-thinking public sector that meets the evolving needs of our nation.\"",
                style: AppFonts.bodyCopy(
                  color: isDark
                      ? const Color(0xFFE5E7EB)
                      : const Color(0xFF1E293B),
                ).copyWith(fontStyle: FontStyle.italic),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMandateCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color subtleFill,
    required Color borderColor,
    required Color accentColor,
  }) {
    const List<String> tabs = ["Our Vision", "Our Mission", "Core Pillars"];

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCard(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.auto_stories_rounded,
                    size: 18, color: accentColor),
              ),
              const SizedBox(width: 10),
              Text(
                "Institutional Mandate",
                style: AppFonts.display(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Interactive Segmented Switcher
          Container(
            padding: const EdgeInsets.all(3.5),
            decoration: BoxDecoration(
              color: subtleFill,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Row(
              children: List.generate(tabs.length, (i) {
                final bool selected = _selectedMandateTab == i;
                return Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (!kIsWeb) HapticFeedback.selectionClick();
                      setState(() => _selectedMandateTab = i);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(
                          vertical: 8.5, horizontal: 6),
                      decoration: BoxDecoration(
                        color: selected ? cardColor : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: selected && !isDark
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ]
                            : null,
                      ),
                      child: Text(
                        tabs[i],
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.text(
                          fontSize: 12.5,
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected ? accentColor : subTextColor,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 16),

          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _selectedMandateTab == 0
                ? AppSelectionArea(
                    key: const ValueKey('vision'),
                    child: Text(
                      "To be the leading public administration training institution in Africa, setting the benchmark for excellence in civil service education, enhancing governmental effectiveness, and contributing to Nigeria’s sustainable development through capacity-building programs, leadership training, and policy research.",
                      style: AppFonts.bodyCopy(
                        color: isDark
                            ? const Color(0xFFE5E7EB)
                            : const Color(0xFF334155),
                      ),
                    ),
                  )
                : _selectedMandateTab == 1
                    ? AppSelectionArea(
                        key: const ValueKey('mission'),
                        child: Text(
                          "To provide cutting-edge administrative training, policy research, and advisory services that foster efficiency, accountability, and innovation in Nigeria’s public sector. We strive to equip government officials with the right skills, ethical standards, and strategic thinking capabilities to meet the demands of modern governance.",
                          style: AppFonts.bodyCopy(
                            color: isDark
                                ? const Color(0xFFE5E7EB)
                                : const Color(0xFF334155),
                          ),
                        ),
                      )
                    : Column(
                        key: const ValueKey('pillars'),
                        children: [
                          _buildPillarRow(
                            icon: Icons.school_outlined,
                            title: "Executive Capacity Building",
                            subtitle:
                                "Management, public administration, ICT, and financial leadership programmes.",
                            accentColor: accentColor,
                            textColor: textColor,
                            subTextColor: subTextColor,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 12),
                          _buildPillarRow(
                            icon: Icons.insights_rounded,
                            title: "Policy Research & Advisory",
                            subtitle:
                                "Evidence-driven institutional reform and advisory services for modern governance.",
                            accentColor: _freshMint,
                            textColor: textColor,
                            subTextColor: subTextColor,
                            isDark: isDark,
                          ),
                          const SizedBox(height: 12),
                          _buildPillarRow(
                            icon: Icons.groups_rounded,
                            title: "Enduring Alumni Network",
                            subtitle:
                                "Connecting cohorts of public administrators and leaders across Nigeria and beyond.",
                            accentColor: _champagneGold,
                            textColor: textColor,
                            subTextColor: subTextColor,
                            isDark: isDark,
                          ),
                        ],
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildPillarRow({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color accentColor,
    required Color textColor,
    required Color subTextColor,
    required bool isDark,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: isDark ? 0.16 : 0.11),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 18, color: accentColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppFonts.display(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppFonts.body(
                  fontSize: 12.5,
                  color: subTextColor,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildContactCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color subtleFill,
    required Color borderColor,
    required Color accentColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCard(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.location_city_rounded,
                    size: 18, color: accentColor),
              ),
              const SizedBox(width: 10),
              Text(
                "Campus & Contact",
                style: AppFonts.display(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildContactTile(
            icon: Icons.location_on_outlined,
            label: "Campus Address",
            value: "Topo, Badagry, Lagos State, Nigeria",
            subtleFill: subtleFill,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            onTap: () => _launchURL(
              "https://www.google.com/maps/search/?api=1&query=Administrative+Staff+College+of+Nigeria+Topo+Badagry",
            ),
            onCopy: () => _copyToClipboard(
              "Topo, Badagry, Lagos State, Nigeria",
              "Address",
            ),
          ),
          const SizedBox(height: 10),
          _buildContactTile(
            icon: Icons.email_outlined,
            label: "Official Email",
            value: "info@ascon.gov.ng",
            subtleFill: subtleFill,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            onTap: () => _launchURL("mailto:info@ascon.gov.ng"),
            onCopy: () => _copyToClipboard("info@ascon.gov.ng", "Email"),
          ),
          const SizedBox(height: 10),
          _buildContactTile(
            icon: Icons.phone_outlined,
            label: "Phone Desk",
            value: "09010121012",
            subtleFill: subtleFill,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            onTap: () => _launchURL("tel:09010121012"),
            onCopy: () => _copyToClipboard("09010121012", "Phone number"),
          ),
          const SizedBox(height: 10),
          _buildContactTile(
            icon: Icons.language_rounded,
            label: "Official Portal",
            value: "www.ascon.gov.ng",
            subtleFill: subtleFill,
            textColor: textColor,
            subTextColor: subTextColor,
            accentColor: accentColor,
            onTap: () => _launchURL("https://ascon.gov.ng"),
            onCopy: () => _copyToClipboard("https://ascon.gov.ng", "Website"),
          ),
        ],
      ),
    );
  }

  Widget _buildContactTile({
    required IconData icon,
    required String label,
    required String value,
    required Color subtleFill,
    required Color textColor,
    required Color subTextColor,
    required Color accentColor,
    required VoidCallback onTap,
    required VoidCallback onCopy,
  }) {
    return Material(
      color: subtleFill,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8.5),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 17, color: accentColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: AppFonts.text(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: subTextColor,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.text(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.copy_rounded, size: 16, color: subTextColor),
                tooltip: "Copy $label",
                visualDensity: VisualDensity.compact,
                onPressed: onCopy,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSocialAndWebsiteCard({
    required bool isDark,
    required Color cardColor,
    required Color textColor,
    required Color subTextColor,
    required Color borderColor,
    required Color accentColor,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: _surfaceCard(isDark: isDark, cardColor: cardColor),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accentColor.withValues(alpha: isDark ? 0.16 : 0.10),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.hub_outlined, size: 18, color: accentColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Connect with ASCON",
                      style: AppFonts.display(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: textColor,
                      ),
                    ),
                    Text(
                      "Follow official institutional channels",
                      style: AppFonts.text(fontSize: 12, color: subTextColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _buildSocialChip(
                icon: FontAwesomeIcons.facebook,
                label: "Facebook",
                color: const Color(0xFF1877F2),
                url: "https://web.facebook.com/ascontopobadagry",
                isDark: isDark,
                textColor: textColor,
                borderColor: borderColor,
              ),
              _buildSocialChip(
                icon: FontAwesomeIcons.xTwitter,
                label: "X",
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                url: "https://x.com/AsconBadagry",
                isDark: isDark,
                textColor: textColor,
                borderColor: borderColor,
              ),
              _buildSocialChip(
                icon: FontAwesomeIcons.linkedin,
                label: "LinkedIn",
                color: const Color(0xFF0077B5),
                url:
                    "https://www.linkedin.com/company/administrative-staff-college-of-nigeria-ascon/about",
                isDark: isDark,
                textColor: textColor,
                borderColor: borderColor,
              ),
              _buildSocialChip(
                icon: FontAwesomeIcons.instagram,
                label: "Instagram",
                color: const Color(0xFFE4405F),
                url: "https://www.instagram.com/asconbadagry",
                isDark: isDark,
                textColor: textColor,
                borderColor: borderColor,
              ),
              _buildSocialChip(
                icon: FontAwesomeIcons.youtube,
                label: "YouTube",
                color: const Color(0xFFFF0000),
                url: "https://www.youtube.com/@asconbadagry9403",
                isDark: isDark,
                textColor: textColor,
                borderColor: borderColor,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 46,
                  child: ElevatedButton.icon(
                    onPressed: () => _launchURL("https://ascon.gov.ng"),
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    label: Text(
                      "Visit Official Website",
                      style: AppFonts.text(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _brandEmerald,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton.icon(
                    onPressed: _shareAsconPlatform,
                    icon: Icon(Icons.share_outlined,
                        size: 16, color: accentColor),
                    label: Text(
                      "Invite",
                      style: AppFonts.text(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: accentColor,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side:
                          BorderSide(color: accentColor.withValues(alpha: 0.45)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSocialChip({
    required FaIconData icon,
    required String label,
    required Color color,
    required String url,
    required bool isDark,
    required Color textColor,
    required Color borderColor,
  }) {
    return Material(
      color: color.withValues(alpha: isDark ? 0.14 : 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: color.withValues(alpha: isDark ? 0.28 : 0.18),
        ),
      ),
      child: InkWell(
        onTap: () => _launchURL(url),
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FaIcon(icon, color: color, size: 16),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppFonts.text(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVersionFooter({
    required bool isDark,
    required Color subTextColor,
    required Color accentColor,
  }) {
    return Column(
      children: [
        FutureBuilder<PackageInfo>(
          future: _packageInfoFuture,
          builder: (context, snapshot) {
            final String label = snapshot.hasData
                ? "ASCON Alumni v${snapshot.data!.version} (${snapshot.data!.buildNumber})"
                : "ASCON Alumni";
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                label,
                style: AppFonts.text(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: accentColor,
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          "© ${DateTime.now().year} Administrative Staff College of Nigeria",
          textAlign: TextAlign.center,
          style: AppFonts.meta(color: subTextColor),
        ),
      ],
    );
  }
}