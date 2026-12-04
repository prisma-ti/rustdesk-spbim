import 'package:flutter/material.dart';

import 'brand_config.dart';

/// Paleta e componentes base da interface SPBIM Hub Bento.
class SpbimTheme {
  SpbimTheme._();

  static const Color sidebarBg = BrandConfig.sidebarBg;
  static const Color sidebarCard = BrandConfig.sidebarCard;
  static const Color sidebarBorder = BrandConfig.sidebarBorder;
  static const Color sidebarMuted = BrandConfig.sidebarMuted;

  static const Color canvasBg = Color(0xFFF4F6FA);
  static const Color cardBg = Colors.white;
  static const Color cardBorder = Color(0xFFE3E7F0);
  static const Color fieldBg = Color(0xFFF8F9FC);
  static const Color fieldBorder = Color(0xFFD2D8E6);

  static const Color ink = BrandConfig.ink;
  static const Color muted = Color(0xFF626B80);

  static const Color orange = BrandConfig.gradientStart;
  static const Color violet = BrandConfig.gradientMid;
  static const Color blue = BrandConfig.accent;

  static const Color ok = Color(0xFF059669);
  static const Color okSoft = Color(0xFFD1FAE5);
  static const Color warn = Color(0xFFD97706);
  static const Color danger = Color(0xFFE11D48);

  static const LinearGradient brandGradient = BrandConfig.brandGradient;

  static BoxDecoration bentoCard({Color? color, double radius = 14}) {
    return BoxDecoration(
      color: color ?? cardBg,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: cardBorder),
      boxShadow: const [
        BoxShadow(
          color: Color(0x0A0F172A),
          blurRadius: 12,
          offset: Offset(0, 3),
        ),
      ],
    );
  }
}

class SpbimGradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final double height;
  final EdgeInsetsGeometry padding;
  final IconData? icon;

  const SpbimGradientButton({
    Key? key,
    required this.label,
    required this.onPressed,
    this.height = 44,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.icon,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Ink(
          height: height,
          padding: padding,
          decoration: BoxDecoration(
            gradient: SpbimTheme.brandGradient,
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(
                color: BrandConfig.buttonShadow,
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 17, color: Colors.white),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
