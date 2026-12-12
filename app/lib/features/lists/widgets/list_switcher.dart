import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../design/motion.dart';
import '../../../design/sheet.dart';
import '../../../design/tokens.dart';
import '../../../design/widgets.dart';

/// One stable control even with dozens of lists and several households.
class ListSwitcher extends StatelessWidget {
  const ListSwitcher({super.key, required this.choices, required this.index, required this.select, this.create});
  final List<Choice<int>> choices;
  final int index;
  final ValueChanged<int> select;
  final VoidCallback? create;

  Future<void> _choose(BuildContext context) async {
    var query = '';
    final picked = await showDenSheet<int>(
      context,
      builder: (sheet) => StatefulBuilder(
        builder: (context, update) {
          final visible = choices.where((e) => '${e.label} ${e.detail ?? ''}'.toLowerCase().contains(query)).toList();
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SheetHeader(title: 'Choose list'),
                if (choices.length > 6) ...[
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Find a list',
                      prefixIcon: Icon(PhosphorIconsRegular.magnifyingGlass),
                    ),
                    onChanged: (v) => update(() => query = v.trim().toLowerCase()),
                  ),
                  const SizedBox(height: Sp.m),
                ],
                if (create != null)
                  TextButton.icon(
                    onPressed: () => Navigator.pop(sheet, -1),
                    icon: const Icon(PhosphorIconsRegular.plus),
                    label: const Text('New list'),
                  ),
                if (visible.isEmpty)
                  const EmptyState(message: 'No matching lists.')
                else
                  GroupCard(
                    child: ChoiceRows<int>(choices: visible, value: index, onChanged: (v) => Navigator.pop(sheet, v)),
                  ),
              ],
            ),
          );
        },
      ),
    );
    if (!context.mounted || picked == null) return;
    if (picked < 0) {
      create?.call();
    } else {
      select(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DenPressable(
      onTap: () => _choose(context),
      semanticLabel: 'Choose list, ${choices[index].label}',
      color: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        child: Row(
          children: [
            Icon(PhosphorIconsRegular.listChecks, color: c.ink),
            const SizedBox(width: 12),
            Expanded(
              child: DenCrossfade(
                child: Text(choices[index].label, key: ValueKey(index), style: context.text.label(c.ink)),
              ),
            ),
            Icon(PhosphorIconsRegular.caretDown, size: 18, color: c.ink),
          ],
        ),
      ),
    );
  }
}
