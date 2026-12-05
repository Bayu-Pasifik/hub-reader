import 'package:material_ui/material_ui.dart';

/// Kotak kecil yang bisa diketuk (mis. pilihan warna) dengan area sentuh 44dp
/// dan label untuk pembaca layar.
class SwatchButton extends StatelessWidget {
  const SwatchButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: selected,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          child: SizedBox(width: 44, height: 44, child: Center(child: child)),
        ),
      );
}
