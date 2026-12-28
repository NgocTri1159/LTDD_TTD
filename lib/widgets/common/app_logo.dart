import 'package:material_ui/material_ui.dart';

/// Logo thương hiệu chính thức của QuizMaster (dùng assets/images/logo.png).
class AppLogo extends StatelessWidget {
  final double size;
  final bool showBorder;
  final bool isCircle;
  final double borderRadius;
  final EdgeInsetsGeometry padding;

  const AppLogo({
    super.key,
    this.size = 76,
    this.showBorder = true,
    this.isCircle = false,
    this.borderRadius = 22,
    this.padding = const EdgeInsets.all(6),
  });

  @override
  Widget build(BuildContext context) {
    final shape = isCircle ? BoxShape.circle : BoxShape.rectangle;
    final radius = isCircle ? null : BorderRadius.circular(borderRadius);

    return Container(
      width: size,
      height: size,
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: shape,
        borderRadius: radius,
        border: showBorder
            ? Border.all(
                color: Colors.white.withValues(alpha: 0.9),
                width: 2.5,
              )
            : null,
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF4F5BFF).withValues(alpha: 0.22),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(isCircle ? size : borderRadius - 4),
        child: Image.asset(
          'assets/images/logo.png',
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => const Icon(
            Icons.school_rounded,
            color: Color(0xFF4F5BFF),
          ),
        ),
      ),
    );
  }
}

/// Dòng thương hiệu gọn gồm logo + tên QuizMaster.
class AppBrandMark extends StatelessWidget {
  final double logoSize;
  final double fontSize;
  final Color textColor;

  const AppBrandMark({
    super.key,
    this.logoSize = 30,
    this.fontSize = 17,
    this.textColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppLogo(
          size: logoSize,
          showBorder: false,
          borderRadius: 9,
          padding: const EdgeInsets.all(3),
        ),
        const SizedBox(width: 8),
        Text(
          'QuizMaster',
          style: TextStyle(
            fontFamily: 'MontserratAlternates',
            fontSize: fontSize,
            fontWeight: FontWeight.w700,
            color: textColor,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }
}
