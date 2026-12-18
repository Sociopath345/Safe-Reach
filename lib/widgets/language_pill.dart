import 'package:material_ui/material_ui.dart';

class LanguagePill extends StatelessWidget {
  const LanguagePill({
    super.key,
    required this.isMyanmar,
    required this.onToggle,
  });
  final bool isMyanmar;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: isMyanmar ? 'Switch to English' : 'Switch to Myanmar',
    child: InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        margin: const EdgeInsets.only(right: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF10243D),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: const Color(0xFF2A4B6E)),
        ),
        child: Text(
          isMyanmar ? 'မြန်မာ' : 'EN',
          style: const TextStyle(
            color: Color(0xFF7DD3FC),
            fontSize: 10,
            fontWeight: FontWeight.w900,
            letterSpacing: 0.4,
          ),
        ),
      ),
    ),
  );
}
