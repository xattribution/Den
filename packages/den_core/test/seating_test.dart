import 'package:den_core/den_core.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late TestClock clock;
  late Den den;
  setUp(() async {
    clock = TestClock.at(DateTime.utc(2026, 5, 1));
    den = await foundFamily(clock);
  });
  tearDown(() => den.close());

  test('children receive seats but cannot set them', () async {
    final kid = await den.addMember(name: 'Lee', role: Role.kid);
    final tablet = await joinDevice(den, clock, member: kid);
    addTearDown(tablet.close);
    final seats = [den.actor!.id, null, kid, 'guest:Pat'];
    final id = await den.saveSeatingTable(name: 'Dinner', seats: seats);
    await sync(den, tablet);
    final chart = tablet.family!.tables.single;
    expect(chart.id, id);
    expect(chart.seats, seats);
    final change = den.history(type: RecordType.family).first;
    expect(change.title, 'the seating chart');
    expect(change.diffs.single.after, {'seatCount': seats.length});
    await expectLater(
      tablet.saveSeatingTable(table: id, revision: chart.revision, remove: true),
      throwsA(isA<PermissionDenied>()),
    );
    expect(tablet.family!.tables.single.id, id);
  });

  test('independent offline tables merge, stale edits cannot overwrite or resurrect', () async {
    final other = await joinDevice(den, clock, member: den.actor!.id);
    addTearDown(other.close);
    final id = await den.saveSeatingTable(name: 'Dinner', seats: [null, null]);
    final first = den.family!.tables.single;
    await other.saveSeatingTable(name: 'Breakfast', seats: ['guest:Pat', null]);
    await exchange(den, other);
    expect(den.family!.tables.map((t) => t.name), ['Breakfast', 'Dinner']);
    await other.saveSeatingTable(table: id, revision: first.revision, name: 'Supper', seats: [null, 'guest:Lee']);
    await sync(other, den);
    await expectLater(den.saveSeatingTable(table: id, revision: first.revision, remove: true), throwsA(isA<InvalidInput>()));
    final next = den.family!.tables.last;
    expect(next.name, 'Supper');
    await den.saveSeatingTable(table: id, revision: next.revision, remove: true);
    await sync(den, other);
    expect(other.family!.tables.single.name, 'Breakfast');
    await expectLater(
      other.saveSeatingTable(table: id, revision: next.revision, name: 'Old', seats: [null, null]),
      throwsA(isA<InvalidInput>()),
    );
  });

  test('offline moves at one table converge to one complete arrangement', () async {
    final parent = den.actor!.id;
    final id = await den.saveSeatingTable(name: 'Supper', seats: [parent, 'guest:Pat', null]);
    final other = await joinDevice(den, clock, member: parent);
    addTearDown(other.close);
    final revision = den.family!.tables.single.revision;
    final left = [null, parent, 'guest:Pat'];
    final right = ['guest:Pat', null, parent];
    await den.saveSeatingTable(table: id, revision: revision, name: 'Left', seats: left);
    await other.saveSeatingTable(table: id, revision: revision, name: 'Right', seats: right);
    await exchange(den, other);
    final result = den.family!.tables.single;
    expect(result.name, anyOf('Left', 'Right'));
    expect(result.seats, result.name == 'Left' ? left : right);
    expect(other.family!.tables.single.seats, result.seats);
    expect(other.family!.tables.single.revision, result.revision);
  });

  test('rejects malformed arrangements before commit and on replay', () async {
    final parent = den.actor!.id;
    for (final seats in <List<String?>>[
      [null],
      List.filled(25, null),
      [parent, parent],
      [null, 'guest:  '],
    ]) {
      expect(checkFields(RecordType.family, {
        'tables.${newId()}': {'name': 'Dinner', 'seats': seats},
      }, creating: false), isNotNull);
      await expectLater(den.saveSeatingTable(name: 'Dinner', seats: seats), throwsA(isA<InvalidInput>()));
    }
    await expectLater(den.saveSeatingTable(name: 'Dinner', seats: [parent, 'unknown']), throwsA(isA<InvalidInput>()));
    expect(den.family!.tables, isEmpty);
  });
}
