import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../app/theme.dart';
import '../core/api.dart';
import '../core/format.dart';
import 'icons.dart';

// ───────────────────────────── Brand ─────────────────────────────

/// Stacked (mark above "MY CV", splash) or horizontal (mark beside "MY CV", login).
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.height = 36, this.horizontal = false});
  final double height;
  final bool horizontal;
  @override
  Widget build(BuildContext context) {
    if (!horizontal) return SvgPicture.asset('assets/brand/logo-wordmark.svg', height: height, semanticsLabel: 'MyCV');
    return Semantics(
      label: 'MyCV',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset('assets/brand/logo-mark.svg', height: height),
          SizedBox(width: height * 0.22),
          SvgPicture.asset('assets/brand/logo-text.svg', height: height * 0.5),
        ],
      ),
    );
  }
}

// ───────────────────────────── Buttons ─────────────────────────────

enum ButtonKind { primary, secondary, ghost, danger }

class AppButton extends StatelessWidget {
  const AppButton({super.key, required this.label, this.onPressed, this.loading = false, this.kind = ButtonKind.primary, this.icon, this.expand = true, this.small = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final ButtonKind kind;
  final IconData? icon;
  final bool expand;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final (bg, fg, border, shadow) = switch (kind) {
      ButtonKind.primary => (AppColors.primary, Colors.white, null, enabled ? AppShadows.primaryGlow : null),
      ButtonKind.secondary => (Colors.white, AppColors.ink, AppColors.border, AppShadows.xs),
      ButtonKind.ghost => (Colors.transparent, AppColors.primaryDark, null, null),
      ButtonKind.danger => (AppColors.error, Colors.white, null, null),
    };
    final height = small ? 40.0 : 52.0;
    final child = loading
        ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: fg))
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon, size: small ? 18 : 20, color: fg), const SizedBox(width: 8)],
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: (small ? AppText.label : AppText.button).copyWith(color: fg),
                ),
              ),
            ],
          );
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      onTap: enabled ? onPressed : null,
      child: Opacity(
        opacity: onPressed == null ? 0.5 : 1,
        child: Container(
          height: height,
          width: expand ? double.infinity : null,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(small ? AppRadius.md : AppRadius.lg),
            border: border == null ? null : Border.all(color: border),
            boxShadow: shadow,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(small ? AppRadius.md : AppRadius.lg),
              onTap: enabled ? onPressed : null,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: small ? 14 : 20),
                child: Center(widthFactor: 1, child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The white rounded square used for back, search, bell and filter buttons.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({super.key, required this.icon, required this.onTap, required this.tooltip, this.dot = false});
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        container: true,
        button: true,
        label: tooltip,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: onTap,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.md), boxShadow: AppShadows.sm),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icon, size: 22, color: AppColors.ink),
                  if (dot)
                    Positioned(
                      top: 10,
                      right: 11,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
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

class TextLink extends StatelessWidget {
  const TextLink(this.label, {super.key, required this.onTap, this.icon});
  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(6),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 16, color: AppColors.primaryDark), const SizedBox(width: 4)],
          Text(label, style: AppText.label.copyWith(color: AppColors.primaryDark)),
        ],
      ),
    ),
  );
}

// ───────────────────────────── Page chrome ─────────────────────────────

/// Back button + centered title + optional trailing action, as in the Figma sub-screens.
class PageTopBar extends StatelessWidget {
  const PageTopBar({super.key, required this.title, this.subtitle, this.trailing, this.onBack});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    // Opened directly (deep link / notification): fall back to the owning tab instead of leaving no way back.
    String? parent;
    if (!canPop && onBack == null) {
      final segs = GoRouter.maybeOf(context)?.state.uri.pathSegments ?? const <String>[];
      if (segs.length > 2) parent = '/${segs[0]}/${segs[1]}';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: [
          if (canPop || onBack != null || parent != null)
            SquareIconButton(icon: AppIcons.back, tooltip: 'Back', onTap: onBack ?? (canPop ? () => Navigator.of(context).maybePop() : () => context.go(parent!)))
          else
            const SizedBox(width: 44),
          Expanded(
            child: Column(
              children: [
                Text(title, style: AppText.h4, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: AppText.bodySmall.copyWith(color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
              ],
            ),
          ),
          trailing ?? const SizedBox(width: 44),
        ],
      ),
    );
  }
}

class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(title, style: AppText.h4.copyWith(fontSize: 17), semanticsLabel: title),
        ),
        if (action != null && onAction != null) TextLink(action!, onTap: onAction!, icon: null),
      ],
    ),
  );
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap, this.color, this.borderColor});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppRadius.lg);
    return Container(
      decoration: BoxDecoration(
        color: color ?? Colors.white,
        borderRadius: radius,
        border: Border.all(color: borderColor ?? AppColors.borderSubtle),
        boxShadow: AppShadows.sm,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

// ───────────────────────────── Status ─────────────────────────────

enum Tone { brand, success, warning, error, info, neutral }

(Color fg, Color bg, Color dot) toneColors(Tone t) => switch (t) {
  Tone.brand => (AppColors.primaryDark, AppColors.brandSofter, AppColors.primary),
  Tone.success => (AppColors.successFg, AppColors.successBg, AppColors.success),
  Tone.warning => (AppColors.warningFg, AppColors.warningBg, AppColors.warning),
  Tone.error => (AppColors.errorFg, AppColors.errorBg, AppColors.error),
  Tone.info => (AppColors.infoFg, AppColors.infoBg, AppColors.info),
  Tone.neutral => (AppColors.neutralFg, AppColors.neutralBg, AppColors.textTertiary),
};

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.tone = Tone.neutral, this.dot = true});
  final String label;
  final Tone tone;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    final (fg, bg, dotColor) = toneColors(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: AppText.caption.copyWith(color: fg, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Soft rounded square holding an icon, used on stat cards and quick actions.
class IconBadge extends StatelessWidget {
  const IconBadge(this.icon, {super.key, this.tone = Tone.brand, this.size = 40, this.solid = false});
  final IconData icon;
  final Tone tone;
  final double size;
  final bool solid;
  @override
  Widget build(BuildContext context) {
    final (fg, bg, dot) = toneColors(tone);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: solid ? dot : bg, borderRadius: BorderRadius.circular(size * 0.3)),
      child: Icon(icon, size: size * 0.5, color: solid ? Colors.white : fg),
    );
  }
}

// ───────────────────────────── People ─────────────────────────────

class InitialsAvatar extends StatelessWidget {
  const InitialsAvatar(this.name, {super.key, this.size = 44, this.square = false});
  final String name;
  final double size;
  final bool square;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(color: AppColors.brandSoft, shape: square ? BoxShape.rectangle : BoxShape.circle, borderRadius: square ? BorderRadius.circular(size * 0.28) : null),
    child: Text(
      initials(name),
      style: AppText.labelLarge.copyWith(color: AppColors.primaryDark, fontSize: size * 0.34),
      semanticsLabel: name,
    ),
  );
}

/// A candidate photo from the API (needs the auth header); falls back to initials.
class AuthedAvatar extends StatelessWidget {
  const AuthedAvatar({super.key, required this.name, required this.url, required this.headers, this.size = 44});
  final String name;
  final String? url;
  final Map<String, String> headers;
  final double size;
  @override
  Widget build(BuildContext context) {
    if (url == null) return InitialsAvatar(name, size: size);
    return ClipOval(
      child: Image.network(
        url!,
        headers: headers,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => InitialsAvatar(name, size: size),
        semanticLabel: name,
      ),
    );
  }
}

// ───────────────────────────── States ─────────────────────────────

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(color: AppColors.brandSoft, shape: BoxShape.circle),
          child: Icon(icon, size: 32, color: AppColors.primary),
        ),
        const SizedBox(height: 16),
        Text(title, style: AppText.h4, textAlign: TextAlign.center),
        if (message != null) ...[
          const SizedBox(height: 6),
          Text(
            message!,
            style: AppText.body.copyWith(color: AppColors.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
        if (action != null) ...[const SizedBox(height: 20), action!],
      ],
    ),
  );
}

class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) {
    final e = ApiException.from(error);
    return EmptyState(
      icon: e.isNetwork ? AppIcons.wifiOff : AppIcons.danger,
      title: e.isNetwork ? 'You’re offline' : 'Couldn’t load this',
      message: e.message,
      action: AppButton(label: 'Try again', icon: AppIcons.refresh, kind: ButtonKind.secondary, expand: false, small: true, onPressed: onRetry),
    );
  }
}

/// Pulsing grey block used while content loads (keeps the layout from jumping).
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.height = 16, this.width, this.radius = 8});
  final double height;
  final double? width;
  final double radius;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween(begin: 0.45, end: 1.0).animate(_c),
    child: Container(
      height: widget.height,
      width: widget.width,
      decoration: BoxDecoration(color: AppColors.muted, borderRadius: BorderRadius.circular(widget.radius)),
    ),
  );
}

class SkeletonCard extends StatelessWidget {
  const SkeletonCard({super.key, this.height = 96});
  final double height;
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.borderSubtle),
    ),
    padding: const EdgeInsets.all(16),
    child: const Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [Skeleton(width: 120, height: 14), Skeleton(width: 70, height: 24)]),
  );
}

// ───────────────────────────── Feedback ─────────────────────────────

void showToast(BuildContext context, String message, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(error ? AppIcons.danger : AppIcons.tickCircle, color: error ? const Color(0xFFFF9A9D) : const Color(0xFF6EE7B7), size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

/// Confirm dialog (destructive actions are always confirmed).
Future<bool> confirmDialog(BuildContext context, {required String title, required String message, required String confirmLabel, bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: AppText.h3),
      content: Text(message, style: AppText.body.copyWith(color: AppColors.textSecondary)),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      actions: [
        Row(
          children: [
            Expanded(
              child: AppButton(label: 'Cancel', kind: ButtonKind.secondary, small: true, onPressed: () => Navigator.pop(c, false)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton(label: confirmLabel, kind: danger ? ButtonKind.danger : ButtonKind.primary, small: true, onPressed: () => Navigator.pop(c, true)),
            ),
          ],
        ),
      ],
    ),
  );
  return ok ?? false;
}
