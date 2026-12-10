import 'dart:ui' show FontFeature, PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/sovereign_locale.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'app_background.dart';

/// Safe theme-token accessor that also works inside standalone MaterialApp widget tests.
GymColors sovereignColors(BuildContext context) {
  SovereignLocale.deviceLanguageReader ??=
      () => PlatformDispatcher.instance.locale.languageCode;
  final ext = Theme.of(context).extension<GymColors>();
  if (ext != null) return ext;
  return Theme.of(context).brightness == Brightness.light
      ? GymColors.light
      : GymColors.dark;
}

const List<FontFeature> kTabularFigures = <FontFeature>[
  FontFeature.tabularFigures(),
];

TextStyle sovereignNumStyle(
  double size, {
  FontWeight weight = FontWeight.w800,
  Color? color,
  double height = 1.15,
}) =>
    AppTheme.f(size, weight: weight, color: color, height: height).copyWith(
      fontFeatures: kTabularFigures,
    );

/// Rebuilds child subtree whenever [SovereignLocale] mode changes.
class SovereignLocaleBuilder extends StatefulWidget {
  const SovereignLocaleBuilder({super.key, required this.builder});
  final WidgetBuilder builder;

  @override
  State<SovereignLocaleBuilder> createState() => _SovereignLocaleBuilderState();
}

class _SovereignLocaleBuilderState extends State<SovereignLocaleBuilder> {
  void _onLocale() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    SovereignLocale.deviceLanguageReader ??=
        () => PlatformDispatcher.instance.locale.languageCode;
    SovereignLocale.addListener(_onLocale);
  }

  @override
  void dispose() {
    SovereignLocale.removeListener(_onLocale);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// Obsidian Sovereign screen scaffold: zero-blur list performance, >=48dp controls,
/// cohesive GymColors palette across Dark / AMOLED / Light themes.
class SovereignScaffold extends StatelessWidget {
  const SovereignScaffold({
    super.key,
    required this.title,
    required this.body,
    this.actions = const <Widget>[],
    this.bgPattern = 'dots',
    this.bgPhoto,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final String bgPattern;
  final String? bgPhoto;

  @override
  Widget build(BuildContext context) => SovereignLocaleBuilder(
        builder: (context) {
          final gc = sovereignColors(context);
          final canPop = Navigator.of(context).canPop();
          return Scaffold(
            backgroundColor: gc.pageBg,
            body: Stack(
              fit: StackFit.expand,
              children: [
                AppBackground(pattern: bgPattern, photo: bgPhoto),
                SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                        child: Row(
                          children: [
                            if (canPop)
                              Semantics(
                                button: true,
                                label: MaterialLocalizations.of(context)
                                    .backButtonTooltip,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    Navigator.of(context).maybePop();
                                  },
                                  child: Container(
                                    width: 48,
                                    height: 48,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: gc.bgRaised,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: gc.border.withValues(alpha: 0.7),
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.arrow_back_rounded,
                                      size: 20,
                                      color: gc.text,
                                    ),
                                  ),
                                ),
                              )
                            else
                              const SizedBox(width: 8),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.f(
                                  18,
                                  weight: FontWeight.w800,
                                  color: gc.text,
                                ),
                              ),
                            ),
                            ...actions,
                          ],
                        ),
                      ),
                      Expanded(child: body),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class SovereignCard extends StatelessWidget {
  const SovereignCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderColor,
    this.color,
    this.radius = 20,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final Color? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? gc.bgRaised,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: borderColor ?? gc.border.withValues(alpha: 0.75),
        ),
      ),
      child: child,
    );
  }
}

class SovereignSectionTitle extends StatelessWidget {
  const SovereignSectionTitle(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.f(
                12,
                weight: FontWeight.w800,
                color: gc.textSecondary,
                letterSpacing: 1.1,
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class SovereignBadge extends StatelessWidget {
  const SovereignBadge({
    super.key,
    required this.text,
    this.color,
    this.fill,
  });

  final String text;
  final Color? color;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    final fg = color ?? gc.accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: fill ?? fg.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: sovereignNumStyle(12, weight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class SovereignNavTile extends StatelessWidget {
  const SovereignNavTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.badge,
    this.accent,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? badge;
  final Color? accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    final tone = accent ?? gc.accent;
    return Semantics(
      button: true,
      label: subtitle == null ? title : '$title, $subtitle',
      child: Material(
        color: gc.bgRaised,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: gc.border.withValues(alpha: 0.75)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 62),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: tone.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, size: 20, color: tone),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.f(
                            15,
                            weight: FontWeight.w700,
                            color: gc.text,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.s(
                              12.5,
                              weight: FontWeight.w500,
                              color: gc.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 8),
                    badge!,
                  ],
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: gc.textTertiary,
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

/// Guaranteed >=48x48dp pill button for 1-handed gym use.
class SovereignPillButton extends StatelessWidget {
  const SovereignPillButton({
    super.key,
    required this.text,
    required this.onTap,
    this.icon,
    this.primary = false,
    this.danger = false,
    this.selected = false,
    this.compact = false,
  });

  final String text;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool primary;
  final bool danger;
  final bool selected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    final enabled = onTap != null;
    final Color bg;
    final Color fg;
    final Color border;
    if (danger) {
      bg = gc.danger.withValues(alpha: selected || primary ? 0.22 : 0.12);
      fg = gc.danger;
      border = gc.danger.withValues(alpha: 0.55);
    } else if (primary) {
      bg = enabled ? gc.accent : gc.mutedFill;
      fg = enabled ? gc.onEmber : gc.textTertiary;
      border = enabled ? gc.accent : gc.border;
    } else if (selected) {
      bg = gc.accentSoft;
      fg = gc.accent;
      border = gc.accent;
    } else {
      bg = gc.bgRaised2;
      fg = enabled ? gc.text : gc.textTertiary;
      border = gc.border;
    }
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: text,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap!();
                },
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: 48,
              minWidth: compact ? 48 : 56,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 17, color: fg),
                    const SizedBox(width: 7),
                  ],
                  Flexible(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sovereignNumStyle(
                        13.5,
                        weight: FontWeight.w700,
                        color: fg,
                      ),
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

/// 5-option 48dp tactile rating strip replacing fussy sliders on gym/readiness screens.
class SovereignRatingStrip extends StatelessWidget {
  const SovereignRatingStrip({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.invertCaution = false,
  });

  final String title;
  final int value;
  final ValueChanged<int> onChanged;
  final bool invertCaution;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    final cautious = invertCaution ? value >= 4 : value <= 2;
    final activeTone = cautious ? gc.warn : gc.sage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: AppTheme.f(14, weight: FontWeight.w700, color: gc.text),
              ),
            ),
            SovereignBadge(text: '$value / 5', color: activeTone),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var n = 1; n <= 5; n++) ...[
              if (n > 1) const SizedBox(width: 8),
              Expanded(
                child: Semantics(
                  button: true,
                  selected: value == n,
                  label: '$title $n / 5',
                  child: Material(
                    color: value == n
                        ? activeTone.withValues(alpha: 0.22)
                        : gc.bgRaised2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                      side: BorderSide(
                        color: value == n ? activeTone : gc.border,
                        width: value == n ? 1.4 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onChanged(n);
                      },
                      child: SizedBox(
                        height: 48,
                        child: Center(
                          child: Text(
                            '$n',
                            style: sovereignNumStyle(
                              15,
                              weight: FontWeight.w800,
                              color: value == n ? activeTone : gc.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class SovereignProgressBar extends StatelessWidget {
  const SovereignProgressBar({
    super.key,
    required this.fraction,
    this.color,
    this.height = 8,
  });

  final double fraction;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final gc = sovereignColors(context);
    final clamped = fraction.isFinite ? fraction.clamp(0.0, 1.0) : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: height,
        child: ColoredBox(
          color: gc.bgRaised2,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: clamped,
              child: ColoredBox(
                color: color ?? gc.accent,
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
