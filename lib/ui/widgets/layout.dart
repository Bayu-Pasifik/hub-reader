import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lebar minimum (dp) untuk tata letak dua panel di layar lebar
/// (tablet, HP lipat, landscape): info seri di kiri, daftar bab di kanan.
const twoPaneBreakpoint = 840.0;

/// Lebar maksimum isi teks bacaan supaya baris tidak terlalu panjang.
const readableTextWidth = 720.0;

/// Tinggi baris chip filter yang ikut skala font sistem (tinggi tetap 52 membuat
/// chip terpotong di skala font besar).
double chipRowHeight(BuildContext context) =>
    math.max(52, MediaQuery.textScalerOf(context).scale(40) + 12);

/// Grid kartu sampul + judul yang tinggi selnya ikut skala font sistem.
///
/// Sama dengan `SliverGridDelegateWithMaxCrossAxisExtent` + `childAspectRatio`,
/// tetapi bagian teks di bawah sampul ([textBlockHeight], pada font 1x) membesar
/// mengikuti [textScale]. Dengan rasio tetap, judul dua baris meluap di font besar.
class TextScaledGridDelegate extends SliverGridDelegate {
  const TextScaledGridDelegate({
    this.maxCrossAxisExtent = 160,
    this.aspectRatio = 0.56,
    this.spacing = 12,
    this.textBlockHeight = 62,
    this.textScale = 1,
    this.columns = 0,
  });

  final double maxCrossAxisExtent;
  final double aspectRatio;
  final double spacing;
  final double textBlockHeight;
  final double textScale;

  /// Jumlah kolom tetap; 0 = otomatis menurut lebar layar ([maxCrossAxisExtent]).
  final int columns;

  @override
  SliverGridLayout getLayout(SliverConstraints constraints) {
    final cols = columns > 0
        ? columns
        : math.max(
            1,
            (constraints.crossAxisExtent / (maxCrossAxisExtent + spacing))
                .ceil());
    final cellWidth =
        (constraints.crossAxisExtent - spacing * (cols - 1)) / cols;
    final extra = textBlockHeight * (textScale.clamp(1.0, 3.0) - 1);
    return SliverGridDelegateWithFixedCrossAxisCount(
      crossAxisCount: cols,
      mainAxisSpacing: spacing,
      crossAxisSpacing: spacing,
      mainAxisExtent: cellWidth / aspectRatio + extra,
    ).getLayout(constraints);
  }

  @override
  bool shouldRelayout(TextScaledGridDelegate old) =>
      old.maxCrossAxisExtent != maxCrossAxisExtent ||
      old.aspectRatio != aspectRatio ||
      old.spacing != spacing ||
      old.textBlockHeight != textBlockHeight ||
      old.textScale != textScale ||
      old.columns != columns;
}

/// Memudarkan tepi kanan daftar yang bisa digeser mendatar (mis. baris chip filter)
/// selama masih ada isi di sebelah kanan, sebagai petunjuk bahwa daftar bisa digeser.
class ScrollEndFade extends StatefulWidget {
  const ScrollEndFade({super.key, required this.child, this.width = 28});

  final Widget child;
  final double width;

  @override
  State<ScrollEndFade> createState() => _ScrollEndFadeState();
}

class _ScrollEndFadeState extends State<ScrollEndFade> {
  bool _more = true;

  bool _onScroll(ScrollMetrics m) {
    final more = m.extentAfter > 1;
    if (more != _more) setState(() => _more = more);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _onScroll(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => _onScroll(n.metrics),
        child: ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) {
            if (!_more) {
              return const LinearGradient(
                      colors: [Color(0xFFFFFFFF), Color(0xFFFFFFFF)])
                  .createShader(rect);
            }
            final stop = (1 - widget.width / rect.width).clamp(0.0, 1.0);
            return LinearGradient(
              colors: const [
                Color(0xFFFFFFFF),
                Color(0xFFFFFFFF),
                Color(0x00FFFFFF)
              ],
              stops: [0, stop, 1],
            ).createShader(rect);
          },
          child: widget.child,
        ),
      ),
    );
  }
}
