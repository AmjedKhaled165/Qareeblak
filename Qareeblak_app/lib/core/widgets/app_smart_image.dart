import 'dart:convert';
import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../config/env_config.dart';
import '../theme/app_theme.dart';

/// Displays remote URLs (via [CachedNetworkImage]), relative `/uploads/...` paths,
/// and base64 `data:image/...` strings with graceful loading and error fallbacks.
class AppSmartImage extends StatelessWidget {
  const AppSmartImage({
    super.key,
    required this.imageUrl,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.fallback,
  });

  final String? imageUrl;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final child = _buildImage(context);
    if (borderRadius == null) return child;
    return ClipRRect(borderRadius: borderRadius!, child: child);
  }

  Widget _buildImage(BuildContext context) {
    final raw = imageUrl?.trim();
    if (raw == null || raw.isEmpty) {
      return _buildFallback(context);
    }

    if (raw.startsWith('data:image')) {
      final bytes = _decodeBase64(raw);
      if (bytes == null) {
        return _buildFallback(context);
      }
      return Image.memory(
        bytes,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, _, _) => _buildFallback(context),
      );
    }

    final resolvedUrl = _resolveUrl(raw);
    final qTheme = context.qTheme;
    return CachedNetworkImage(
      imageUrl: resolvedUrl,
      width: width,
      height: height,
      fit: fit,
      placeholder: (_, _) => Container(
        width: width,
        height: height,
        color: qTheme.shimmerBase,
        alignment: Alignment.center,
        child: Icon(
          LucideIcons.image,
          size: 22,
          color: qTheme.textMuted.withValues(alpha: 0.5),
        ),
      ),
      errorWidget: (_, _, _) => _buildFallback(context),
    );
  }

  String _resolveUrl(String url) {
    if (url.startsWith('http://') || url.startsWith('https://')) {
      return url;
    }
    final base = EnvConfig.socketUrl.endsWith('/')
        ? EnvConfig.socketUrl.substring(0, EnvConfig.socketUrl.length - 1)
        : EnvConfig.socketUrl;
    final path = url.startsWith('/') ? url : '/$url';
    return '$base$path';
  }

  Uint8List? _decodeBase64(String dataUri) {
    final commaIdx = dataUri.indexOf(',');
    if (commaIdx == -1 || commaIdx >= dataUri.length - 1) return null;
    try {
      return base64Decode(dataUri.substring(commaIdx + 1));
    } catch (_) {
      return null;
    }
  }

  Widget _buildFallback(BuildContext context) {
    if (fallback != null) {
      return SizedBox(width: width, height: height, child: fallback);
    }
    final qTheme = context.qTheme;
    return Container(
      width: width,
      height: height,
      color: qTheme.elevatedSurface,
      alignment: Alignment.center,
      child: Icon(
        LucideIcons.image,
        size: 28,
        color: qTheme.textMuted,
      ),
    );
  }
}
