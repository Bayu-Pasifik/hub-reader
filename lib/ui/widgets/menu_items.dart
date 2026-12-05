import 'package:material_ui/material_ui.dart';

/// Item menu ⋮ yang bisa dicentang. Teks tetap rata kiri seperti item lain; tanda centang
/// ada di kanan. (CheckedPopupMenuItem bawaan menyisakan kolom centang di kiri sehingga
/// teksnya tampak bergeser ke tengah saat belum dicentang.)
class ToggleMenuItem<T> extends PopupMenuItem<T> {
  ToggleMenuItem({super.key, required T super.value, required bool checked, required Widget child})
      : super(
          child: Row(
            children: [
              Expanded(child: child),
              if (checked) const Padding(padding: EdgeInsets.only(left: 12), child: Icon(Icons.check, size: 20)),
            ],
          ),
        );
}
