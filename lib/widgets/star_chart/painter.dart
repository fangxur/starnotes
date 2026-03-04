// StarChart Painter - 使用 CustomPainter 绘制 2D 星图（含星光闪烁、诞生动效、星座连线）
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:aurora_notes/providers/star_chart_provider.dart';

class StarChartPainter extends CustomPainter {
  final List<StarNode> nodes;
  final List<StarConnection> connections;
  /// Temporary search-result connections (golden style).
  final List<StarConnection> searchConnections;
  final int? selectedId;
  final Set<int> highlightedIds;
  final Offset canvasOffset;
  final double scale;
  final double twinklePhase; // 0.0 ~ ∞，由外部 AnimationController 驱动
  final int? birthId;        // 正在播放诞生动效的星点 ID
  final double birthPhase;   // 0.0 ~ 1.0，由 birthController.value 驱动

  StarChartPainter({
    required this.nodes,
    required this.connections,
    this.searchConnections = const [],
    this.selectedId,
    this.highlightedIds = const {},
    this.canvasOffset = Offset.zero,
    this.scale = 1.0,
    this.twinklePhase = 0.0,
    this.birthId,
    this.birthPhase = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(canvasOffset.dx, canvasOffset.dy);
    canvas.scale(scale);

    _drawSearchConnections(canvas);
    _drawConnections(canvas);
    _drawStars(canvas);

    // Birth effect drawn on top of everything so it's always visible
    if (birthId != null && birthPhase > 0 && birthPhase < 1.0) {
      final birthNode = nodes.where((n) => n.id == birthId).firstOrNull;
      if (birthNode != null) _drawBirthEffect(canvas, birthNode);
    }

    canvas.restore();
  }

  // ─── Search Connections (golden) ─────────────────────────────────────────

  void _drawSearchConnections(Canvas canvas) {
    for (final conn in searchConnections) {
      final from = nodes.where((n) => n.id == conn.fromId).firstOrNull;
      final to = nodes.where((n) => n.id == conn.toId).firstOrNull;
      if (from == null || to == null) continue;

      // Glow layer
      canvas.drawLine(
        from.position,
        to.position,
        Paint()
          ..color = const Color(0xFFD4A843).withAlpha((conn.strength * 50).toInt())
          ..strokeWidth = 6.0 * conn.strength
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );

      // Solid core line
      canvas.drawLine(
        from.position,
        to.position,
        Paint()
          ..color = const Color(0xFFD4A843).withAlpha((conn.strength * 190).toInt())
          ..strokeWidth = 1.2 * conn.strength + 0.4
          ..style = PaintingStyle.stroke,
      );

      // Endpoint glow dots
      for (final pos in [from.position, to.position]) {
        canvas.drawCircle(
          pos,
          3.0 * conn.strength,
          Paint()
            ..color = const Color(0xFFE8C870).withAlpha((conn.strength * 160).toInt()),
        );
      }
    }
  }

  // ─── Echo Connections (blue) ─────────────────────────────────────────────

  void _drawConnections(Canvas canvas) {
    for (final conn in connections) {
      final from = nodes.where((n) => n.id == conn.fromId).firstOrNull;
      final to = nodes.where((n) => n.id == conn.toId).firstOrNull;
      if (from == null || to == null) continue;

      // Layer 1: soft glow (blurred wide stroke)
      canvas.drawLine(
        from.position,
        to.position,
        Paint()
          ..color = const Color(0xFF5A9EC8).withAlpha((conn.strength * 45).toInt())
          ..strokeWidth = 5.0 * conn.strength
          ..style = PaintingStyle.stroke
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
      );

      // Layer 2: crisp dashed core line
      final path = Path()
        ..moveTo(from.position.dx, from.position.dy)
        ..lineTo(to.position.dx, to.position.dy);
      canvas.drawPath(
        _createDashedPath(path, dashLength: 10, gapLength: 6),
        Paint()
          ..color = const Color(0xFF6C9EC8).withAlpha((conn.strength * 170).toInt())
          ..strokeWidth = 1.3 * conn.strength + 0.4
          ..style = PaintingStyle.stroke,
      );

      // Layer 3: small glow dots at each endpoint
      for (final pos in [from.position, to.position]) {
        canvas.drawCircle(
          pos,
          2.8 * conn.strength,
          Paint()
            ..color = const Color(0xFF8AB8D8).withAlpha((conn.strength * 140).toInt()),
        );
      }
    }
  }

  // ─── Stars ───────────────────────────────────────────────────────────────

  /// 根据 node.id 确定性地分配恒星光谱色（蓝白→白→黄→橙→红）
  Color _spectralColor(int id, double brightness) {
    // 用两个不同质数哈希，让颜色分布更均匀
    final specSeed = (id * 2654435761) % 100;
    final double hue;
    final double sat;
    final double lig;
    if (specSeed < 14) {
      // O/B 型：蓝色
      hue = 215.0 + (specSeed % 14) * 1.5;
      sat = 0.85; lig = 0.72 + brightness * 0.15;
    } else if (specSeed < 35) {
      // A 型：蓝白/白
      hue = 200.0 + (specSeed % 10) * 2.0;
      sat = 0.40; lig = 0.88 + brightness * 0.10;
    } else if (specSeed < 58) {
      // F/G 型：黄白/金黄
      hue = 42.0 + (specSeed % 12) * 1.5;
      sat = 0.72; lig = 0.78 + brightness * 0.14;
    } else if (specSeed < 78) {
      // K 型：橙
      hue = 22.0 + (specSeed % 10) * 1.2;
      sat = 0.82; lig = 0.68 + brightness * 0.14;
    } else {
      // M 型：红橙
      hue = 4.0 + (specSeed % 10) * 1.0;
      sat = 0.78; lig = 0.60 + brightness * 0.12;
    }
    return HSLColor.fromAHSL(1.0, hue, sat, lig.clamp(0.0, 1.0)).toColor();
  }

  void _drawStars(Canvas canvas) {
    final isFiltering = highlightedIds.isNotEmpty;

    for (final node in nodes) {
      final isSelected = node.id == selectedId;
      final isHighlighted = !isFiltering || highlightedIds.contains(node.id);
      final baseBrightness = isHighlighted ? node.brightness : 0.08;

      // 闪烁动画
      final phaseOffset = (node.id * 137.508) % (2 * math.pi);
      final freq = 0.3 + ((node.id * 73) % 100) / 100.0 * 0.9;
      final amplitude = 0.3 + (1.0 - baseBrightness) * 0.4;
      final twinkle = math.sin(twinklePhase * freq + phaseOffset) * amplitude;
      final brightness = (baseBrightness + twinkle).clamp(0.05, 1.0);

      // 星等（决定物理大小）：5% 极大、15% 大、30% 中、50% 小
      final magSeed = (node.id * 1664525 + 1013904223) % 100;
      final sizeMult = magSeed < 5  ? 2.4
                     : magSeed < 20 ? 1.7
                     : magSeed < 50 ? 1.0
                     : 0.55;

      final coreRadius = isSelected ? 4.2 : (0.7 + brightness * 2.4) * sizeMult;
      final glowRadius  = isSelected ? 26.0 : (5.0 + brightness * 24.0) * math.max(sizeMult, 0.7);

      final starColor = _spectralColor(node.id, brightness);
      final coreColor = isSelected
          ? Colors.white
          : Color.lerp(starColor, Colors.white, 0.50 + brightness * 0.30)!;

      // 外晕
      canvas.drawCircle(
        node.position,
        glowRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              starColor.withAlpha((brightness * 55).toInt()),
              starColor.withAlpha((brightness * 20).toInt()),
              starColor.withAlpha(0),
            ],
            stops: const [0.0, 0.4, 1.0],
          ).createShader(Rect.fromCircle(center: node.position, radius: glowRadius)),
      );

      // 内晕
      final innerGlowRadius = glowRadius * 0.42;
      canvas.drawCircle(
        node.position,
        innerGlowRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              coreColor.withAlpha((brightness * 140).toInt()),
              starColor.withAlpha((brightness * 45).toInt()),
              starColor.withAlpha(0),
            ],
            stops: const [0.0, 0.5, 1.0],
          ).createShader(
              Rect.fromCircle(center: node.position, radius: innerGlowRadius)),
      );

      // 核心
      canvas.drawCircle(
        node.position,
        coreRadius,
        Paint()..color = coreColor
            .withAlpha((185 + brightness * 70).toInt().clamp(0, 255)),
      );

      // 十字衍射光（大且亮的星才显示）
      if (brightness > 0.75 && sizeMult >= 1.0 && !isSelected) {
        final sparkLen = glowRadius * 0.85;
        final sparkAlpha =
            ((brightness - 0.75) / 0.25 * 65).toInt().clamp(0, 65);
        final sparkPaint = Paint()
          ..color = coreColor.withAlpha(sparkAlpha)
          ..strokeWidth = 0.7
          ..style = PaintingStyle.stroke;
        canvas.drawLine(
          Offset(node.position.dx - sparkLen, node.position.dy),
          Offset(node.position.dx + sparkLen, node.position.dy),
          sparkPaint,
        );
        canvas.drawLine(
          Offset(node.position.dx, node.position.dy - sparkLen),
          Offset(node.position.dx, node.position.dy + sparkLen),
          sparkPaint,
        );
      }

      if (isSelected) _drawLabel(canvas, node);
    }
  }

  // ─── Birth Effect ─────────────────────────────────────────────────────────

  void _drawBirthEffect(Canvas canvas, StarNode node) {
    final p = birthPhase;
    final hueShift = ((node.id * 47) % 30) - 15;
    final starColor =
        HSLColor.fromAHSL(1.0, (210 + hueShift).toDouble(), 0.65, 0.78)
            .toColor();

    // ① Central white flash: expands 8 → 50px, fades quickly (p 0 → 0.45)
    if (p < 0.45) {
      final t = p / 0.45;
      final flashRadius = 8.0 + t * 42.0;
      canvas.drawCircle(
        node.position,
        flashRadius,
        Paint()
          ..shader = RadialGradient(
            colors: [
              Colors.white.withAlpha(((1.0 - t) * 240).toInt()),
              const Color(0xFF8AB8D8).withAlpha(((1.0 - t) * 160).toInt()),
              Colors.transparent,
            ],
            stops: const [0.0, 0.55, 1.0],
          ).createShader(
              Rect.fromCircle(center: node.position, radius: flashRadius)),
      );
    }

    // ② Primary shockwave ring: radius 0 → 90px, fades (p 0 → 0.65)
    if (p < 0.65) {
      final t = p / 0.65;
      final ringRadius = t * 90.0;
      canvas.drawCircle(
        node.position,
        ringRadius,
        Paint()
          ..color = Colors.white.withAlpha(((1.0 - t) * 210).toInt())
          ..strokeWidth = 2.8 * (1.0 - t) + 0.5
          ..style = PaintingStyle.stroke,
      );
    }

    // ③ Secondary colored ring: slower, larger (p 0.08 → 0.90)
    if (p > 0.08 && p < 0.90) {
      final t = ((p - 0.08) / 0.82).clamp(0.0, 1.0);
      final ringRadius = t * 140.0;
      canvas.drawCircle(
        node.position,
        ringRadius,
        Paint()
          ..color = starColor.withAlpha(((1.0 - t) * 155).toInt())
          ..strokeWidth = 1.8 * (1.0 - t) + 0.3
          ..style = PaintingStyle.stroke,
      );
    }

    // ④ Stardust: 6 tiny particles radiating outward (p 0.10 → 0.85)
    if (p > 0.10 && p < 0.85) {
      final t = ((p - 0.10) / 0.75).clamp(0.0, 1.0);
      final dustRadius = t * 70.0;
      final dustAlpha = ((1.0 - t) * 210).toInt();
      for (int i = 0; i < 6; i++) {
        final angle = i * (math.pi * 2 / 6) + p * 0.8;
        final dx = node.position.dx + dustRadius * math.cos(angle);
        final dy = node.position.dy + dustRadius * math.sin(angle);
        canvas.drawCircle(
          Offset(dx, dy),
          2.2 * (1.0 - t) + 0.6,
          Paint()..color = starColor.withAlpha(dustAlpha),
        );
      }
    }

    // ⑤ Extra inner glow burst on the star itself (p 0 → 0.35)
    if (p < 0.35) {
      final t = p / 0.35;
      final burstRadius = 6.0 + (1.0 - t) * 18.0;
      canvas.drawCircle(
        node.position,
        burstRadius,
        Paint()..color = Colors.white.withAlpha(((1.0 - t) * 180).toInt()),
      );
    }
  }

  // ─── Label ───────────────────────────────────────────────────────────────

  void _drawLabel(Canvas canvas, StarNode node) {
    final textSpan = TextSpan(
      text: node.preview.length > 15
          ? '${node.preview.substring(0, 15)}…'
          : node.preview,
      style: const TextStyle(
        color: Color(0xFFCCE8FF),
        fontSize: 11,
        fontFamily: 'PingFang SC',
      ),
    );
    final painter = TextPainter(
      text: textSpan,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 120);

    final rect = Rect.fromLTWH(
      node.position.dx + 12,
      node.position.dy - 8,
      painter.width + 8,
      painter.height + 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(4)),
      Paint()..color = const Color(0xFF1A2B3D).withAlpha(200),
    );
    painter.paint(canvas, Offset(node.position.dx + 16, node.position.dy - 6));
  }

  // ─── Dashed Path ─────────────────────────────────────────────────────────

  Path _createDashedPath(Path source,
      {double dashLength = 5, double gapLength = 3}) {
    final dest = Path();
    for (final metric in source.computeMetrics()) {
      double distance = 0.0;
      bool draw = true;
      while (distance < metric.length) {
        final len = draw ? dashLength : gapLength;
        if (draw) {
          dest.addPath(
            metric.extractPath(distance, distance + len),
            Offset.zero,
          );
        }
        distance += len;
        draw = !draw;
      }
    }
    return dest;
  }

  @override
  bool shouldRepaint(StarChartPainter oldDelegate) {
    return oldDelegate.nodes != nodes ||
        oldDelegate.connections != connections ||
        oldDelegate.searchConnections != searchConnections ||
        oldDelegate.selectedId != selectedId ||
        oldDelegate.highlightedIds != highlightedIds ||
        oldDelegate.canvasOffset != canvasOffset ||
        oldDelegate.scale != scale ||
        oldDelegate.twinklePhase != twinklePhase ||
        oldDelegate.birthId != birthId ||
        oldDelegate.birthPhase != birthPhase;
  }
}
