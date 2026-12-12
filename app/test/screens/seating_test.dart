import 'package:den_app/features/family/screens/seating_screen.dart';
import 'package:den_app/features/family/widgets/table_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/shots.dart';
import 'family_fakes.dart';

void main() {
  testWidgets('A parent fills a table, swaps two places, seats a guest, saves and rotates', (tester) async {
    final state = await demo(tester);
    await pumpScreen(tester, const SeatingScreen(), state: state, pushed: true);
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    Future<void> save() async {
      final target = find.text('Save table');
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(target);
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pumpAndSettle();
    }

    await tap(find.text('Add table').first);
    await tester.enterText(find.byType(TextField), 'Kitchen');
    await tester.pumpAndSettle();
    await tap(find.text('Fill with family'));
    final people = state.den.members;
    await matchShot('seating_editor_phone');
    await tap(find.byKey(const ValueKey('seat-0')));
    await tap(find.text(people[1].name));
    await tap(find.byKey(const ValueKey('seat-2')));
    await tester.enterText(find.byType(TextField).last, 'Sam');
    await tester.pumpAndSettle();
    await tap(find.text('Seat guest'));
    await save();
    final saved = state.den.family!.tables.single;
    expect(saved.name, 'Kitchen');
    expect(saved.seats.take(3), [people[1].id, people[0].id, 'guest:Sam']);
    expect(find.byType(TableChart), findsOneWidget);
    await matchShot('seating_phone');
    await tap(find.text('Edit'));
    await tap(find.byType(Switch).first);
    await tap(find.byType(Switch).last);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(8);
    await tester.pumpAndSettle();
    await save();
    final extended = state.den.family!.tables.single;
    expect(extended.head && extended.foot, isTrue);
    expect(extended.seats, hasLength(10));
    expect(extended.seats[1], people[1].id);
    expect(extended.seats.whereType<String>(), saved.seats.whereType<String>());
    await matchShot('seating_extended_phone');
    await tap(find.text('Edit'));
    await tap(find.text('Rotate'));
    await save();
    expect(state.den.family!.tables.single.seats.first, people[1].id);
  });

  testWidgets('Long labels at 200 percent, sixteen seats and read-only child', (tester) async {
    final state = await littleKidTablet(
      tester,
      prepare: (phone) async {
        await phone.saveSeatingTable(
          name: 'Everyone at the kitchen table',
          seats: ['guest:A guest with a very long name', ...List<String?>.filled(15, null)],
        );
      },
    );
    withTextScale(tester, 2);
    await pumpScreen(tester, const SeatingScreen(), state: state, size: const Size(320, 680), night: true);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Add table'), findsNothing);
    expect(find.textContaining('A guest'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
