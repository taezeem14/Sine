import 'dart:async';
import 'package:flutter/material.dart';
import '../theme/ember_theme.dart';

/// Captured UI styling & root Overlay handle so notifications triggered right
/// before/after closing a sheet or dialog still display above all open sheets
/// with the active theme typography loaded.
class SineToastHost {
  final OverlayState? overlay;
  final ThemeData theme;
  final EdgeInsets padding;
  final EdgeInsets viewInsets;
  final ScaffoldMessengerState? messenger;

  const SineToastHost({
    required this.overlay,
    required this.theme,
    required this.padding,
    required this.viewInsets,
    this.messenger,
  });

  void show({
    required String message,
    bool isError = false,
    Color? backgroundColor,
    Color? textColor,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? leading,
    Duration duration = const Duration(seconds: 3),
  }) {
    SineToast.showWithHost(
      this,
      message: message,
      isError: isError,
      backgroundColor: backgroundColor,
      textColor: textColor,
      actionLabel: actionLabel,
      onAction: onAction,
      leading: leading,
      duration: duration,
    );
  }
}

/// Top-z floating notification renderer that always paints above modal bottom
/// sheets (e.g. PlaylistDetailSheet, TrackOptionsSheet) and dialogs while
/// strictly inheriting the app's loaded GoogleFonts typography.
class SineToast {
  static OverlayEntry? _activeEntry;
  static Timer? _dismissTimer;

  static SineToastHost capture(BuildContext context) {
    final theme = Theme.of(context);
    final overlay = Overlay.maybeOf(context, rootOverlay: true) ??
        Navigator.maybeOf(context, rootNavigator: true)?.overlay;
    final mq = MediaQuery.maybeOf(context);
    return SineToastHost(
      overlay: overlay,
      theme: theme,
      padding: mq?.padding ?? EdgeInsets.zero,
      viewInsets: mq?.viewInsets ?? EdgeInsets.zero,
      messenger: ScaffoldMessenger.maybeOf(context),
    );
  }

  static void dismissCurrent() {
    _dismissTimer?.cancel();
    _dismissTimer = null;
    final entry = _activeEntry;
    _activeEntry = null;
    if (entry != null) {
      try {
        entry.remove();
      } catch (_) {}
      try {
        entry.dispose();
      } catch (_) {}
    }
  }

  static void show(
    BuildContext context, {
    required String message,
    bool isError = false,
    Color? backgroundColor,
    Color? textColor,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? leading,
    Duration duration = const Duration(seconds: 3),
  }) {
    showWithHost(
      capture(context),
      message: message,
      isError: isError,
      backgroundColor: backgroundColor,
      textColor: textColor,
      actionLabel: actionLabel,
      onAction: onAction,
      leading: leading,
      duration: duration,
    );
  }

  static void showWithHost(
    SineToastHost host, {
    required String message,
    bool isError = false,
    Color? backgroundColor,
    Color? textColor,
    String? actionLabel,
    VoidCallback? onAction,
    Widget? leading,
    Duration duration = const Duration(seconds: 3),
  }) {
    dismissCurrent();

    final theme = host.theme;
    final snackTheme = theme.snackBarTheme;
    final bodyStyle = theme.textTheme.bodyMedium;
    final baseStyle = snackTheme.contentTextStyle ?? bodyStyle ?? const TextStyle();
    final resolvedFontFamily = baseStyle.fontFamily ?? bodyStyle?.fontFamily;
    final resolvedFallback = baseStyle.fontFamilyFallback ?? bodyStyle?.fontFamilyFallback;
    final resolvedTextStyle = baseStyle.copyWith(
      fontFamily: resolvedFontFamily,
      fontFamilyFallback: resolvedFallback,
      color: textColor ?? (isError ? Colors.white : EmberColors.textPrimary),
      fontSize: 13.5,
      fontWeight: FontWeight.w500,
      decoration: TextDecoration.none,
    );

    final labelBase = theme.textTheme.labelLarge ?? resolvedTextStyle;
    final actionTextStyle = labelBase.copyWith(
      fontFamily: labelBase.fontFamily ?? resolvedFontFamily,
      fontFamilyFallback: labelBase.fontFamilyFallback ?? resolvedFallback,
      color: isError ? Colors.white : theme.colorScheme.primary,
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
      decoration: TextDecoration.none,
    );

    final overlay = host.overlay;
    if (overlay != null && overlay.mounted) {
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (ctx) => _SineToastOverlayCard(
          theme: theme,
          message: message,
          isError: isError,
          backgroundColor: backgroundColor ??
              (isError ? EmberColors.error : (snackTheme.backgroundColor ?? EmberColors.elevatedSurface(EmberColors.isOledBlack))),
          textStyle: resolvedTextStyle,
          actionTextStyle: actionTextStyle,
          actionLabel: actionLabel,
          leading: leading,
          bottomOffset: host.viewInsets.bottom + host.padding.bottom + 18,
          onAction: onAction == null
              ? null
              : () {
                  dismissCurrent();
                  onAction();
                },
          onDismiss: () {
            if (identical(_activeEntry, entry)) {
              dismissCurrent();
            } else {
              try {
                entry.remove();
              } catch (_) {}
              try {
                entry.dispose();
              } catch (_) {}
            }
          },
        ),
      );
      _activeEntry = entry;
      overlay.insert(entry);
      _dismissTimer = Timer(duration, () {
        if (identical(_activeEntry, entry)) {
          dismissCurrent();
        }
      });
      return;
    }

    // Headless test fallback when no Overlay is mounted
    final messenger = host.messenger;
    if (messenger != null && messenger.mounted) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: backgroundColor ?? (isError ? EmberColors.error : snackTheme.backgroundColor),
          duration: duration,
          content: Text(message, style: resolvedTextStyle),
          action: (actionLabel != null && onAction != null)
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: isError ? Colors.white : theme.colorScheme.primary,
                  onPressed: onAction,
                )
              : null,
        ),
      );
    }
  }
}

class _SineToastOverlayCard extends StatefulWidget {
  final ThemeData theme;
  final String message;
  final bool isError;
  final Color backgroundColor;
  final TextStyle textStyle;
  final TextStyle actionTextStyle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;
  final Widget? leading;
  final double bottomOffset;

  const _SineToastOverlayCard({
    required this.theme,
    required this.message,
    required this.isError,
    required this.backgroundColor,
    required this.textStyle,
    required this.actionTextStyle,
    required this.bottomOffset,
    required this.onDismiss,
    this.actionLabel,
    this.onAction,
    this.leading,
  });

  @override
  State<_SineToastOverlayCard> createState() => _SineToastOverlayCardState();
}

class _SineToastOverlayCardState extends State<_SineToastOverlayCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 190),
    );
    final curved = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _fade = curved;
    _slide = Tween<Offset>(begin: const Offset(0, 0.25), end: Offset.zero).animate(curved);
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      right: 16,
      bottom: widget.bottomOffset,
      child: Theme(
        data: widget.theme,
        child: Material(
          type: MaterialType.transparency,
          child: SlideTransition(
            position: _slide,
            child: FadeTransition(
              opacity: _fade,
              child: Dismissible(
                key: ValueKey('sine_toast_${widget.message.hashCode}'),
                direction: DismissDirection.horizontal,
                onDismissed: (_) => widget.onDismiss(),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  decoration: BoxDecoration(
                    color: widget.backgroundColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: widget.isError
                          ? Colors.white.withValues(alpha: 0.22)
                          : EmberColors.outlineVariant.withValues(alpha: 0.8),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      if (widget.leading != null) ...[
                        widget.leading!,
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: DefaultTextStyle(
                          style: widget.textStyle,
                          child: Text(
                            widget.message,
                            style: widget.textStyle,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      if (widget.actionLabel != null && widget.onAction != null) ...[
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: widget.onAction,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            child: Text(widget.actionLabel!, style: widget.actionTextStyle),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
