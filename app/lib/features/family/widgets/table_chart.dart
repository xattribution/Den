import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../design/motion.dart';
import '../../../design/tokens.dart';
import '../../../design/widgets.dart';

String seatName(Den den, String? seat) {
  if (seat == null) return 'Empty';
  if (seat.startsWith('guest:')) return seat.substring(6);
  return den.member(seat)?.name ?? 'Former member';
}

/// Counterclockwise from the top left. Paired rows keep opposite seats aligned
/// when a long name or a larger font needs several lines.
class TableChart extends StatelessWidget {
  const TableChart({super.key, required this.den, required this.seats, this.pick});

  final Den den;
  final List<String?> seats;
  final ValueChanged<int>? pick;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    Widget chair(int i) {
      final id = seats[i];
      final person = id == null ? null : den.member(id);
      final label = seatName(den, id);
      final content = Padding(
        padding: const EdgeInsets.symmetric(vertical: Sp.s),
        child: Column(
          children: [
            if (person != null)
              DenAvatar(person, size: 48)
            else
              Container(
                height: 48,
                width: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: c.ink3),
                ),
                child: Icon(
                  id != null
                      ? PhosphorIconsRegular.user
                      : pick == null
                      ? PhosphorIconsRegular.chair
                      : PhosphorIconsRegular.plus,
                  color: c.ink,
                ),
              ),
            const SizedBox(height: Sp.xs),
            Text('${i + 1} · $label', style: t.label(id == null ? c.ink2 : c.ink), textAlign: TextAlign.center),
          ],
        ),
      );
      final description = 'Seat ${i + 1}, $label';
      if (pick == null) return Semantics(label: description, excludeSemantics: true, child: content);
      return DenPressable(key: ValueKey('seat-$i'), onTap: () => pick!(i), semanticLabel: description, child: content);
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: FractionallySizedBox(
            widthFactor: .28,
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: Sp.s),
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: c.line),
              ),
            ),
          ),
        ),
        Column(
          children: [
            for (var i = 0; i < (seats.length + 1) ~/ 2; i++)
              Row(
                children: [
                  Expanded(flex: 35, child: chair(i)),
                  const Spacer(flex: 30),
                  Expanded(flex: 35, child: i == seats.length - i - 1 ? const SizedBox.shrink() : chair(seats.length - 1 - i)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}
