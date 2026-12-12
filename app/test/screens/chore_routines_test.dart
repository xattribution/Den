import 'package:den_app/app/app_state.dart';
import 'package:den_app/app/den_app.dart';
import 'package:den_app/design/theme.dart';
import 'package:den_app/design/tokens.dart';
import 'package:den_app/design/forms/forms.dart';
import 'package:den_app/design/pictograms.dart';
import 'package:den_app/features/chores/screens/chore_editor.dart';
import 'package:den_app/features/chores/words/chore_words.dart';
import 'package:den_app/features/shared_screens/widgets/kid_parts.dart';
import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/shots.dart';
import 'family_fakes.dart';

void main() {
  test('Only the steps assigned to each child appear, and speech skips finished steps', () async {
    final den = (await demoState()).den;
    final kids = den.members.where((m) => m.isKid).toList();
    final owner = kids.first.id;
    final helper = kids.last.id;
    final day = den.todayDate();
    final id = await den.addChore(
      title: 'Team tidy',
      owner: OwnerMember(owner),
      schedule: ChoreSchedule.once(day),
      steps: [
        const ChoreStep(id: 'a', text: 'Sort', icon: 'laundry'),
        const ChoreStep(id: 'b', text: 'Fold'),
        ChoreStep(id: 'c', text: 'Hang up', owner: helper),
      ],
    );
    KidJob? job(String kid) => kidJobs(den, day, kid).where((j) => j.day.chore.id == id).firstOrNull;
    expect(stepPicture(job(owner)!.steps.first), Pictograms.chores['laundry']);
    expect(job(owner)!.readAloud, 'Team tidy. Sort. Fold');
    expect(job(helper)!.readAloud, 'Team tidy. Hang up');
    await den.setStep(id, day, 'a', true);
    expect(job(owner)!.readAloud, 'Team tidy. Fold');
    await den.setStep(id, day, 'b', true);
    expect(job(owner)!.done, isTrue);
    expect(job(helper)!.done, isFalse);
    expect(job(owner)!.day.done, isFalse);
    await den.setStep(id, day, 'c', true);
    expect(job(helper)!.day.done, isTrue);
    await den.updateChore(id, {
      'steps': [ChoreStep(id: 'c', text: 'Hang up', owner: helper)],
    });
    expect(job(owner), isNull);
  });

  test('Rotation preview skips unscheduled days and ignores past occurrences', () {
    final spec = ScheduleSpec(repeat: Repeat.weekdays, start: '2026-10-17');
    expect(spec.occurrences('2026-10-16').take(2), ['2026-10-19', '2026-10-20']);
    expect(spec.occurrences('2026-10-23').take(2), ['2026-10-23', '2026-10-26']);
    spec.repeat = Repeat.days;
    expect(spec.occurrences('2026-10-16'), isEmpty);
    spec.repeat = Repeat.once;
    expect(spec.occurrences('2026-10-16'), ['2026-10-17']);
  });

  test('Editing unrelated fields preserves every unsupported recurrence', () {
    for (final rule in [
      'FREQ=MONTHLY;INTERVAL=2;BYMONTHDAY=15',
      'FREQ=MONTHLY;BYMONTHDAY=-1',
      'FREQ=MONTHLY;BYMONTHDAY=1,15',
      'FREQ=MONTHLY;BYDAY=MO',
      'FREQ=DAILY;BYDAY=MO,TU',
      'FREQ=WEEKLY;BYDAY=FR;COUNT=4',
    ]) {
      final spec = ScheduleSpec.fromSchedule(ChoreSchedule.repeating(rule, '2026-10-01'), today: '2026-10-16');
      expect(spec.raw, rule);
      expect(spec.toSchedule().rrule, rule);
    }
  });

  testWidgets('A routine fills editable steps without overwriting the title or creating a chore', (tester) async {
    final state = await demoIn(tester);
    final count = state.den.chores.length;
    await pumpScreen(tester, const ChoreEditorScreen(), state: state);
    expect(find.byType(PictogramGrid), findsNothing);
    await tester.tap(find.byTooltip('Change picture, Check mark'));
    await tester.pumpAndSettle();
    expect(find.byType(PictogramGrid), findsOneWidget);
    await tester.tap(find.byIcon(Pictograms.chores['bed']!));
    await tester.pumpAndSettle();
    expect(find.byType(PictogramGrid), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'Get ready');
    await tester.tap(find.text('Routines'));
    await tester.pumpAndSettle();
    await tester.tap(findWords('School morning'));
    await tester.pumpAndSettle();
    expect(find.text('Get ready'), findsOneWidget);
    expect(find.byTooltip('Change picture, Bed'), findsOneWidget);
    expect(find.text('Routines'), findsNothing);
    await tester.scrollUntilVisible(find.text('Pack backpack'), 300, scrollable: find.byType(Scrollable).first);
    await tester.enterText(find.widgetWithText(TextField, 'Pack backpack'), 'Pack lunch');
    expect(find.text('Pack lunch'), findsOneWidget);
    expect(state.den.chores.length, count);
  });

  testWidgets('A parent saves an editable routine as a normal assigned chore', (tester) async {
    final state = await demoIn(tester);
    final router = buildRouter(state);
    addTearDown(router.dispose);
    tester.view.physicalSize = const Size(390, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await loadFonts();
    await tester.pumpWidget(
      DenScope(
        state: state,
        child: MaterialApp.router(routerConfig: router, theme: denTheme(DenColors.day)),
      ),
    );
    router.go('/chore/new');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Routines'));
    await tester.pumpAndSettle();
    await tester.tap(findWords('School morning'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Leo').first);
    await tester.tap(find.text('Weekdays'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      await tester.tap(find.text('Add chore'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
    final chore = state.den.chores.singleWhere((c) => c.title == 'School morning');
    expect(chore.icon, 'backpack');
    expect((chore.owner as OwnerMember).id, state.den.members.singleWhere((m) => m.name == 'Leo').id);
    expect(chore.steps.map((s) => s.id).toSet(), hasLength(4));
    expect(chore.schedule.rrule, 'FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR');
  });
}
