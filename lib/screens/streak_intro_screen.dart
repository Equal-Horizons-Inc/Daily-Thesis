import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import '../widgets/press_button.dart';
import '../widgets/reveal.dart';

/// Shown once, immediately after onboarding, to introduce streak tracking
/// before the user lands on the main paper feed.
class StreakIntroScreen extends StatelessWidget {
  final VoidCallback onContinue;

  const StreakIntroScreen({super.key, required this.onContinue});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                children: [
                  const Spacer(),

                  // ── Core Headline ────────────────────────────────────────
                  Reveal(
                    delay: const Duration(milliseconds: 0),
                    child: Text(
                      'Build a habit of\neveryday reading.',
                      textAlign: TextAlign.center,
                      style: (textTheme.headlineMedium ?? const TextStyle()).copyWith(
                        fontSize: 32,
                        fontWeight: FontWeight.w600,
                        color: palette.textPrimary,
                        height: 1.2,
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),

                  const SizedBox(height: 44),

                  // ── Minimal Streak & Weekly Strip ────────────────────────
                  Reveal(
                    delay: const Duration(milliseconds: 300),
                    child: _StreakStrip(palette: palette),
                  ),

                  const Spacer(),

                  // ── Main Action CTA ───────────────────────────────────────
                  Reveal(
                    delay: const Duration(milliseconds: 600),
                    child: PressButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        onContinue();
                      },
                      child: Container(
                        width: double.infinity,
                        height: 52,
                        decoration: BoxDecoration(
                          color: palette.buttonPrimary,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Start Reading Today',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: palette.buttonPrimaryText,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                              color: palette.buttonPrimaryText.withValues(alpha: 0.8),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Streak & Weekly Strip ──────────────────────────────────────────────────

class _StreakStrip extends StatelessWidget {
  final AppPalette palette;

  const _StreakStrip({required this.palette});

  @override
  Widget build(BuildContext context) {
    const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.local_fire_department_rounded,
              color: Colors.deepOrange,
              size: 24,
            ),
            const SizedBox(width: 8),
            Text(
              '1 Day Streak',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: palette.textPrimary,
                letterSpacing: -0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(days.length, (index) {
            final isCompleted = index == 0;
            final isCurrent = index == 1;
            final isReward = index == days.length - 1;

            return _DayCircle(
              label: days[index],
              palette: palette,
              isCompleted: isCompleted,
              isCurrent: isCurrent,
              isReward: isReward,
            );
          }),
        ),
      ],
    );
  }
}

class _DayCircle extends StatelessWidget {
  final String label;
  final AppPalette palette;
  final bool isCompleted;
  final bool isCurrent;
  final bool isReward;

  const _DayCircle({
    required this.label,
    required this.palette,
    this.isCompleted = false,
    this.isCurrent = false,
    this.isReward = false,
  });

  @override
  Widget build(BuildContext context) {
    Color bg = Colors.transparent;
    Color border = palette.border;
    Widget child = Text(
      label,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: palette.textSecondary,
      ),
    );

    if (isCompleted) {
      bg = palette.textPrimary.withValues(alpha: 0.1);
      border = palette.textPrimary.withValues(alpha: 0.2);
      child = Icon(
        Icons.check_rounded,
        size: 14,
        color: palette.textPrimary,
      );
    } else if (isCurrent) {
      bg = Colors.deepOrange;
      border = Colors.deepOrange;
      child = const Icon(
        Icons.local_fire_department_rounded,
        size: 14,
        color: Colors.white,
      );
    } else if (isReward) {
      bg = Colors.lightBlue.shade50.withValues(alpha: 0.16);
      border = Colors.lightBlue.shade300.withValues(alpha: 0.5);
      child = Icon(
        Icons.ac_unit_rounded,
        size: 13,
        color: Colors.lightBlue.shade300,
      );
    }

    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: border),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}
