import 'package:cached_network_image/cached_network_image.dart';
import '../../core/net/image_cache.dart';
import '../theme/neo_brutal.dart';
import 'retry_scope.dart';
import 'package:material_ui/material_ui.dart';

/// Sampul rasio 3:4.
class CoverImage extends StatelessWidget {
  const CoverImage({super.key, required this.url, this.width, this.borderRadius = 8});

  final String? url;
  final double? width;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final resolved = (url == null || url!.isEmpty) ? null : url;
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: scheme.onSurfaceVariant),
    );

    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 3 / 4,
        child: DecoratedBox(
          decoration: NeoBrutal.box(context, r: borderRadius, offset: const Offset(3, 3)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(borderRadius > 2 ? borderRadius - 2 : 0),
            child: resolved == null
                ? placeholder
                : RetryScope(
                    builder: (_, retry) => CachedNetworkImage(cacheManager: AppImageCache.instance,
                      imageUrl: resolved,
                      fit: BoxFit.cover,
                      fadeInDuration: const Duration(milliseconds: 150),
                      placeholder: (_, __) => placeholder,
                      errorWidget: (_, __, ___) => RetryPlaceholder(compact: true, onRetry: retry),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
