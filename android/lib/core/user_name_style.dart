import 'package:material_ui/material_ui.dart';

class UserNameStyle {
  const UserNameStyle(this.id, this.label, this.colors);

  final String id;
  final String label;
  final List<Color> colors;
}

/// Soft, low-saturation gradients. IDs are kept stable for existing profiles,
/// only the palettes and a couple of loud names were toned down.
const userNameStyles = <UserNameStyle>[
  UserNameStyle('aurora', 'Аврора', [Color(0xFF7FB3E8), Color(0xFFB9A3E3)]),
  UserNameStyle('sunset', 'Закат', [Color(0xFFF29B7E), Color(0xFFE87A90)]),
  UserNameStyle('ocean', 'Океан', [Color(0xFF5BA7C9), Color(0xFF3D7EA6)]),
  UserNameStyle('fire', 'Терракота', [Color(0xFFE39A7B), Color(0xFFC9755A)]),
  UserNameStyle('candy', 'Карамель', [Color(0xFFF2A7B5), Color(0xFFE8B98F)]),
  UserNameStyle('mint', 'Мята', [Color(0xFF7CCBB0), Color(0xFF55A99A)]),
  UserNameStyle('gold', 'Золото', [Color(0xFFE5C687), Color(0xFFC7A25E)]),
  UserNameStyle('neon', 'Изумруд', [Color(0xFF55B79A), Color(0xFF2F8F83)]),
  UserNameStyle('ice', 'Лёд', [Color(0xFFB7D2E8), Color(0xFF86A9CC)]),
  UserNameStyle('rainbow', 'Перламутр', [
    Color(0xFFE7B7C2),
    Color(0xFFE7C99A),
    Color(0xFFA9CDB0),
    Color(0xFF9FBEDC),
    Color(0xFFC4B3E3),
  ]),
  UserNameStyle('rose', 'Роза', [Color(0xFFE39BA4), Color(0xFFC4707F)]),
  UserNameStyle('violet', 'Фиалка', [Color(0xFFB9A4DE), Color(0xFF8E7BC4)]),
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
