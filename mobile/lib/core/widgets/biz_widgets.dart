import 'dart:io';

import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bizledger/app/theme/app_theme.dart';
import 'package:bizledger/core/errors/error_translator.dart';
import 'package:bizledger/core/l10n/app_strings.dart';
import 'package:bizledger/core/l10n/locale_controller.dart';

/// Brand mark used on Splash, Welcome, and Auth headers.
class BizLedgerLogo extends StatelessWidget {
  const BizLedgerLogo({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [colorScheme.primary, AppTheme.secondaryAmber],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: colorScheme.primary.withValues(alpha: 0.22),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Icon(
        Icons.account_balance_wallet_rounded,
        size: size * 0.52,
        color: Colors.white,
      ),
    );
  }
}

/// Visual badge showing product stock health or archive state.
class StockStatusBadge extends ConsumerWidget {
  const StockStatusBadge({
    super.key,
    required this.currentStock,
    required this.isLowStock,
    required this.isArchived,
  });

  final Decimal currentStock;
  final bool isLowStock;
  final bool isArchived;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(appStringsProvider);
    if (isArchived) {
      return _BadgePill(
        label: s.tr('Archived'),
        color: Theme.of(context).colorScheme.outline,
      );
    }
    if (currentStock <= Decimal.zero) {
      return _BadgePill(
        label: s.tr('Out of Stock'),
        color: AppTheme.errorRed,
      );
    }
    if (isLowStock) {
      return _BadgePill(
        label: s.tr('Low Stock'),
        color: AppTheme.warningAmber,
      );
    }
    return _BadgePill(
      label: s.tr('In Stock'),
      color: AppTheme.successGreen,
    );
  }
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Summary metric card for dashboard and inventory overview screens.
class MetricCard extends StatefulWidget {
  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.subtitle,
    this.accentColor,
    this.onTap,
    this.animationIndex = 0,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? subtitle;
  final Color? accentColor;
  final VoidCallback? onTap;
  final int animationIndex;

  @override
  State<MetricCard> createState() => _MetricCardState();
}

class _MetricCardState extends State<MetricCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.accentColor ?? theme.colorScheme.primary;
    final delayMs = (widget.animationIndex.clamp(0, 6)) * 55;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 360 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, progress, child) {
        return Opacity(
          opacity: progress,
          child: Transform.translate(
            offset: Offset(0, (1 - progress) * 14),
            child: Transform.scale(
              scale: 0.96 + (0.04 * progress),
              child: child,
            ),
          ),
        );
      },
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: Card(
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(
              color: accent.withValues(alpha: 0.18),
              width: 1,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accent.withValues(alpha: 0.06),
                  theme.colorScheme.surface.withValues(alpha: 0.0),
                ],
              ),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: widget.onTap,
              onTapDown: widget.onTap != null
                  ? (_) => setState(() => _pressed = true)
                  : null,
              onTapUp: widget.onTap != null
                  ? (_) => setState(() => _pressed = false)
                  : null,
              onTapCancel: widget.onTap != null
                  ? () => setState(() => _pressed = false)
                  : null,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(widget.icon, size: 19, color: accent),
                        ),
                        const Spacer(),
                        if (widget.onTap != null)
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          widget.value,
                          maxLines: 1,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (widget.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        widget.subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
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
    );
  }
}

/// Displays a product photo from local phone storage or an HTTP(S) URL.
class ProductImageThumbnail extends StatelessWidget {
  const ProductImageThumbnail({
    super.key,
    required this.imagePathOrUrl,
    this.size = 56,
    this.borderRadius = 12,
  });

  final String? imagePathOrUrl;
  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final raw = (imagePathOrUrl ?? '').trim();

    Widget placeholder() => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(borderRadius),
      ),
      child: Icon(
        Icons.inventory_2_outlined,
        size: size * 0.45,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );

    if (raw.isEmpty) {
      return placeholder();
    }

    final uri = Uri.tryParse(raw);
    final isRemote =
        uri != null && (uri.scheme == 'http' || uri.scheme == 'https');

    Widget imageWidget;
    if (isRemote) {
      imageWidget = Image.network(
        raw,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder(),
      );
    } else {
      final localPath = (uri != null && uri.scheme == 'file')
          ? uri.toFilePath()
          : raw;
      final file = File(localPath);
      if (!file.existsSync()) {
        return placeholder();
      }
      imageWidget = Image.file(
        file,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder(),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: imageWidget,
    );
  }
}

/// Helper to display consistent snackbars for errors and confirmations.
void showAppSnackBar(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  AppStrings strings = const AppStrings(AppLanguage.en);
  try {
    strings = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(appStringsProvider);
  } catch (_) {
    // Fallback to English if shown outside ProviderScope.
  }

  final display = isError
      ? ErrorTranslator.toUserMessage(message, strings)
      : strings.tr(message);

  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(display),
      behavior: SnackBarBehavior.floating,
      backgroundColor: isError ? AppTheme.errorRed : null,
    ),
  );
}
