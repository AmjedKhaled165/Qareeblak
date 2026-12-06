import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../constants/app_spacing.dart';
import '../theme/app_theme.dart';

enum _ButtonVariant { primary, secondary, destructive, outline, ghost }

/// Tactile 3D-inspired Primary CTA button matching web `.btn-3d` Indigo action.
class AppPrimaryButton extends StatelessWidget {
  const AppPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.height = AppSpacing.buttonHeight,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final double height;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return _QareeblakButton(
      label: label,
      onPressed: onPressed,
      isLoading: isLoading,
      icon: icon,
      height: height,
      expanded: expanded,
      variant: _ButtonVariant.primary,
    );
  }
}

/// Secondary Orange CTA button matching Partner actions (`#F97316`).
class AppSecondaryButton extends StatelessWidget {
  const AppSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.height = AppSpacing.buttonHeight,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final double height;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return _QareeblakButton(
      label: label,
      onPressed: onPressed,
      isLoading: isLoading,
      icon: icon,
      height: height,
      expanded: expanded,
      variant: _ButtonVariant.secondary,
    );
  }
}

/// Destructive red button for ban/cancel/delete confirmations.
class AppDestructiveButton extends StatelessWidget {
  const AppDestructiveButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.height = AppSpacing.buttonHeight,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final double height;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return _QareeblakButton(
      label: label,
      onPressed: onPressed,
      isLoading: isLoading,
      icon: icon,
      height: height,
      expanded: expanded,
      variant: _ButtonVariant.destructive,
    );
  }
}

/// Bordered outline button.
class AppOutlineButton extends StatelessWidget {
  const AppOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.height = AppSpacing.buttonHeight,
    this.expanded = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final double height;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return _QareeblakButton(
      label: label,
      onPressed: onPressed,
      isLoading: isLoading,
      icon: icon,
      height: height,
      expanded: expanded,
      variant: _ButtonVariant.outline,
    );
  }
}

/// Subtle ghost text/icon button.
class AppGhostButton extends StatelessWidget {
  const AppGhostButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.icon,
    this.height = AppSpacing.buttonHeightSm,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final double height;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    return _QareeblakButton(
      label: label,
      onPressed: onPressed,
      isLoading: isLoading,
      icon: icon,
      height: height,
      expanded: expanded,
      variant: _ButtonVariant.ghost,
    );
  }
}

class _QareeblakButton extends StatefulWidget {
  const _QareeblakButton({
    required this.label,
    required this.onPressed,
    required this.isLoading,
    required this.icon,
    required this.height,
    required this.expanded,
    required this.variant,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;
  final IconData? icon;
  final double height;
  final bool expanded;
  final _ButtonVariant variant;

  @override
  State<_QareeblakButton> createState() => _QareeblakButtonState();
}

class _QareeblakButtonState extends State<_QareeblakButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final qTheme = context.qTheme;
    final isDisabled = widget.onPressed == null || widget.isLoading;

    final Color background;
    final Color foreground;
    final BorderSide? border;
    final Color? shadowColor;

    switch (widget.variant) {
      case _ButtonVariant.primary:
        background = theme.colorScheme.primary;
        foreground = Colors.white;
        border = null;
        shadowColor = theme.colorScheme.primary.withValues(alpha: 0.3);
      case _ButtonVariant.secondary:
        background = AppColors.secondary;
        foreground = Colors.white;
        border = null;
        shadowColor = AppColors.secondary.withValues(alpha: 0.3);
      case _ButtonVariant.destructive:
        background = AppColors.error;
        foreground = Colors.white;
        border = null;
        shadowColor = AppColors.error.withValues(alpha: 0.25);
      case _ButtonVariant.outline:
        background = Colors.transparent;
        foreground = theme.colorScheme.onSurface;
        border = BorderSide(color: qTheme.cardBorder, width: 1.2);
        shadowColor = null;
      case _ButtonVariant.ghost:
        background = Colors.transparent;
        foreground = theme.colorScheme.primary;
        border = null;
        shadowColor = null;
    }

    final child = Row(
      mainAxisSize: widget.expanded ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (widget.isLoading) ...[
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(foreground),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
        ] else if (widget.icon != null) ...[
          Icon(widget.icon, size: 19, color: foreground),
          const SizedBox(width: AppSpacing.xs),
        ],
        Flexible(
          child: Text(
            widget.label,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: foreground,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );

    return AnimatedScale(
      scale: _pressed && !isDisabled ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 110),
      child: Opacity(
        opacity: isDisabled ? 0.55 : 1.0,
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          elevation: shadowColor != null && !_pressed ? 4 : 0,
          shadowColor: shadowColor,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            onTap: isDisabled ? null : widget.onPressed,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            child: Container(
              height: widget.height,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                border: border != null ? Border.fromBorderSide(border) : null,
              ),
              alignment: Alignment.center,
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
