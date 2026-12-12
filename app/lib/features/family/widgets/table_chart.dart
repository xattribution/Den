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
  const TableChart({super.key, required this.den, required this.seats, this.head = false, this.foot = false, this.pick});

  final bool head, foot;
  final Den den;
  final List<String?> seats;
  final ValueChanged<int>? pick;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = context.text;
    final start = head ? 1 : 0;
    final count = seats.length - start - (foot ? 1 : 0);
    final middle = start + (count + 1) ~/ 2;
    Widget chair(int i) {
      final id = seats[i];
      final person = id == null ? null : den.member(id);
      final label = seatName(den, id);
      final content = Padding(
        key: ValueKey(id),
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
      final position = head && i == 0
          ? 'Head'
          : foot && i == middle
          ? 'Foot'
          : 'Seat ${i + 1}';
      final description = '$position, $label';
      if (pick == null) {
        return Semantics(
          label: description,
          excludeSemantics: true,
          child: DenCrossfade(alignment: Alignment.center, child: content),
        );
      }
      return DenPressable(
        key: ValueKey('seat-$i'),
        onTap: () => pick!(i),
        semanticLabel: description,
        child: DenCrossfade(alignment: Alignment.center, child: content),
      );
    }

    return Column(
      children: [
        if (head) Center(child: chair(0)),
        Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: FractionallySizedBox(
                widthFactor: .28,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: Sp.s),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Color.alphaBlend(const Color(0x206c4219), c.card),
                        Color.alphaBlend(const Color(0x22ffc166), c.card),
                        Color.alphaBlend(const Color(0x206c4219), c.card),
                      ],
                    ),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: c.line),
                  ),
                  child: Center(child: Icon(PhosphorIconsRegular.forkKnife, size: 24, color: c.ink3)),
                ),
              ),
            ),
            Column(
              children: [
                for (var i = 0; i < (count + 1) ~/ 2; i++)
                  Row(
                    children: [
                      Expanded(flex: 35, child: chair(start + i)),
                      const Spacer(flex: 30),
                      Expanded(flex: 35, child: i >= count ~/ 2 ? const SizedBox.shrink() : chair(seats.length - 1 - i)),
                    ],
                  ),
              ],
            ),
          ],
        ),
        if (foot) Center(child: chair(middle)),
      ],
    );
  }
}
