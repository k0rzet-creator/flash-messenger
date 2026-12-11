import 'package:material_ui/material_ui.dart';

class UserNameStyle {
  const UserNameStyle(this.id, this.label, this.colors);

  final String id;
  final String label;
  final List<Color> colors;
}

const userNameStyles = <UserNameStyle>[
  UserNameStyle('aurora', 'Аврора', [Color(0xFF4FACFE), Color(0xFFA855F7)]),
  UserNameStyle('sunset', 'Закат', [Color(0xFFFF7A18), Color(0xFFFF2D6F)]),
  UserNameStyle('ocean', 'Океан', [Color(0xFF22D3EE), Color(0xFF2563EB)]),
  UserNameStyle('fire', 'Огонь', [Color(0xFFF97316), Color(0xFFEF4444), Color(0xFFFACC15)]),
  UserNameStyle('candy', 'Карамель', [Color(0xFFF472B6), Color(0xFFA78BFA)]),
  UserNameStyle('mint', 'Мята', [Color(0xFF34D399), Color(0xFF06B6D4)]),
  UserNameStyle('gold', 'Золото', [Color(0xFFFDE047), Color(0xFFF59E0B), Color(0xFFD97706)]),
  UserNameStyle('neon', 'Неон', [Color(0xFF22FF88), Color(0xFF00E5FF), Color(0xFFC084FC)]),
  UserNameStyle('ice', 'Лёд', [Color(0xFFE0F2FE), Color(0xFF7DD3FC), Color(0xFF38BDF8)]),
  UserNameStyle('rainbow', 'Радуга', [
    Color(0xFFFF4D4D),
    Color(0xFFFFB020),
    Color(0xFF37D67A),
    Color(0xFF2F9BFF),
    Color(0xFFB15CFF),
  ]),
  UserNameStyle('rose', 'Роза', [Color(0xFFFB7185), Color(0xFFE11D48)]),
  UserNameStyle('violet', 'Фиалка', [Color(0xFFC084FC), Color(0xFF7C3AED)]),
];

UserNameStyle? userNameStyleById(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final style in userNameStyles) {
    if (style.id == id) return style;
  }
  return null;
}

/// Renders a display name with an optional server-side gradient style.
class StyledUserName extends StatelessWidget {
  const StyledUserName(
    this.name, {
    super.key,
    this.styleId,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
  });

  final String name;
  final String? styleId;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final gradient = userNameStyleById(styleId);
    final base = style ?? DefaultTextStyle.of(context).style;
    if (gradient == null) {
      return Text(
        name,
        style: base,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      );
    }
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (bounds) => LinearGradient(
        colors: gradient.colors,
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
      ).createShader(bounds),
      child: Text(
        name,
        style: base.copyWith(color: Colors.white),
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
      ),
    );
  }
}
