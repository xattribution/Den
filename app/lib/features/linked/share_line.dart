import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';

import '../../design/tokens.dart';
import '../../design/widgets.dart';

/// One thing this family may share: its name, then Off, See or Change.
class ShareLine extends StatelessWidget {
  const ShareLine({super.key, required this.label, required this.value, required this.onChanged});

  final String label;
  final ShareLevel? value;
  static const options = <ShareLevel?, String>{null: 'Off', ShareLevel.see: 'See', ShareLevel.edit: 'Change'};
  final ValueChanged<ShareLevel?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Sp.s),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Sp.m,
        runSpacing: Sp.s,
        children: [
          Text(label, style: t.body(c.ink)),
          DenSegmented<ShareLevel?>(options: options, value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
