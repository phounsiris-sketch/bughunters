import 'package:material_ui/material_ui.dart';

import '../theme/app_tokens.dart';
import '../theme/type_scale.dart';
import 'gs_pressable.dart';

/// web `.tgl`: the 50 x 30 switch (--border track, --primary when on, white knob)
class GsToggle extends StatelessWidget {
  const GsToggle({super.key, required this.value, required this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Semantics(
      toggled: value,
      enabled: onChanged != null,
      child: GsPressable(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Opacity(
          opacity: onChanged == null ? .45 : 1,
          child: AnimatedContainer(
            duration: Gs.dur,
            width: 50,
            height: 30,
            decoration: BoxDecoration(color: value ? tk.primary : tk.border, borderRadius: BorderRadius.circular(15)),
            child: AnimatedAlign(
              duration: Gs.dur,
              curve: Gs.easeOut,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                margin: const EdgeInsets.all(3),
                width: 24,
                height: 24,
                decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Color(0x4D000000), blurRadius: 3, offset: Offset(0, 1))]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
