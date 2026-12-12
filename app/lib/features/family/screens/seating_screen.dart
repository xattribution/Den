import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/app_state.dart';
import '../../../design/forms/fields.dart';
import '../../../design/sheet.dart';
import '../../../design/tokens.dart';
import '../../../design/widgets.dart';
import '../widgets/family_parts.dart';
import '../widgets/person_sheets.dart' show sheetPadding;
import '../widgets/table_chart.dart';

class SeatingScreen extends StatelessWidget {
  const SeatingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch(const {RecordType.family});
    final tables = app.den.family?.tables ?? const <SeatingTable>[];
    final manage = app.allows(DenAction.manageFamily);
    void edit([SeatingTable? table]) {
      showDenSheet<void>(
        context,
        builder: (_) => _Editor(table: table, family: app.den.familyId!),
      );
    }

    return DenPage(
      title: 'Seating chart',
      bottom: manage
          ? FilledButton.icon(onPressed: edit, icon: const Icon(PhosphorIconsRegular.plus), label: const Text('Add table'))
          : null,
      children: [
        if (tables.isEmpty) EmptyState(message: manage ? 'Add a table to give everyone a seat.' : 'No tables yet.'),
        for (final table in tables)
          Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(header: true, child: Text(table.name, style: context.text.label(context.colors.ink))),
                  ),
                  if (manage) OutlinedButton(onPressed: () => edit(table), child: const Text('Edit')),
                ],
              ),
              TableChart(den: app.den, seats: _activeSeats(app.den, table)),
            ],
          ),
      ],
    );
  }
}

List<String?> _activeSeats(Den den, SeatingTable table) => [
  for (final s in table.seats)
    if (s == null || s.startsWith('guest:') || den.member(s) != null) s else null,
];

class _Editor extends StatefulWidget {
  const _Editor({required this.table, required this.family});
  final SeatingTable? table;
  final String family;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _name = TextEditingController(text: widget.table?.name ?? '');
  late final List<String?> _seats;
  bool _remove = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final den = DenScope.read(context).den;
    _seats = widget.table == null
        ? List<String?>.filled(den.members.length.clamp(2, 16), null, growable: true)
        : _activeSeats(den, widget.table!);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick(int i) async {
    FocusScope.of(context).unfocus();
    final chosen = await showDenSheet<String>(
      context,
      builder: (_) => _ChooseSeat(seats: _seats, index: i),
    );
    if (!mounted || chosen == null) return;
    setState(() {
      final old = _seats.indexOf(chosen);
      if (old >= 0) _seats[old] = _seats[i];
      _seats[i] = chosen.isEmpty ? null : chosen;
    });
  }

  Future<void> _save() async {
    if (_saving || widget.family != DenScope.read(context).den.familyId) return;
    final table = widget.table;
    setState(() => _saving = true);
    final problem = await tryWrite(
      () => context.actions.run('save_seating_table', {
        if (table != null) ...{'table': table.id, 'revision': table.revision},
        if (_remove)
          'remove': true
        else ...{
          'name': _name.text.trim(),
          'seats': [for (final seat in _seats) seat ?? ''],
        },
      }),
    );
    if (!mounted) return;
    if (problem == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = problem;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final den = context.watch(const {RecordType.family}).den;
    if (den.familyId != widget.family) return const SheetHeader(title: 'Family changed');
    return SingleChildScrollView(
      padding: sheetPadding.copyWith(bottom: MediaQuery.viewInsetsOf(context).bottom + Sp.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: widget.table == null ? 'Add table' : 'Edit table'),
          LabeledField(
            label: 'Table name',
            child: TextField(
              controller: _name,
              maxLength: 60,
              enabled: !_saving,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Kitchen', counterText: ''),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: Sp.m),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Seats', style: context.text.label(context.colors.ink)),
              NumberStepper(
                label: 'Seats',
                value: _seats.length,
                min: 2,
                max: 16,
                onChanged: (n) {
                  if (n < _seats.length && !_seats.contains(null)) {
                    showNote(context, 'Empty a seat first.');
                    return;
                  }
                  setState(() {
                    if (n < _seats.length) {
                      _seats.removeAt(_seats.lastIndexOf(null));
                    } else {
                      _seats.add(null);
                    }
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: Sp.s),
          Text(
            'Tap a seat to choose or swap. Everyone in this family can see the chart.',
            style: context.text.meta(context.colors.ink2),
          ),
          TableChart(den: den, seats: _seats, pick: _saving ? null : _pick),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Sp.s,
            children: [
              if (_seats.contains(null) && den.members.any((m) => !_seats.contains(m.id)))
                OutlinedButton(
                  onPressed: () => setState(() {
                    for (final m in den.members) {
                      final i = _seats.indexOf(null);
                      if (i < 0) break;
                      if (!_seats.contains(m.id)) _seats[i] = m.id;
                    }
                  }),
                  child: const Text('Fill with family'),
                ),
              if (_seats.any((s) => s != null))
                OutlinedButton.icon(
                  onPressed: () => setState(() => _seats.add(_seats.removeAt(0))),
                  icon: const Icon(PhosphorIconsRegular.arrowClockwise),
                  label: const Text('Rotate'),
                ),
            ],
          ),
          const SizedBox(height: Sp.l),
          if (_error != null)
            Semantics(liveRegion: true, child: Text(_error!, style: context.text.body(context.colors.destructive))),
          if (_remove)
            ConfirmPanel(
              message: 'Remove this table for everyone?',
              confirmLabel: 'Remove',
              destructive: true,
              busy: _saving,
              onConfirm: _save,
              onCancel: () => setState(() => _remove = false),
            )
          else ...[
            FilledButton(onPressed: _saving || _name.text.trim().isEmpty ? null : _save, child: const Text('Save table')),
            if (widget.table != null)
              TextButton(
                onPressed: _saving ? null : () => setState(() => _remove = true),
                child: Text('Remove table', style: context.text.label(context.colors.destructive)),
              ),
          ],
        ],
      ),
    );
  }
}

class _ChooseSeat extends StatefulWidget {
  const _ChooseSeat({required this.seats, required this.index});
  final List<String?> seats;
  final int index;

  @override
  State<_ChooseSeat> createState() => _ChooseSeatState();
}

class _ChooseSeatState extends State<_ChooseSeat> {
  String _guest = '';

  @override
  Widget build(BuildContext context) {
    final den = context.watch(const {}).den;
    final seats = widget.seats;
    final current = seats[widget.index];
    void choose(String id) => Navigator.of(context).pop(id);
    return SingleChildScrollView(
      padding: sheetPadding.copyWith(bottom: MediaQuery.viewInsetsOf(context).bottom + Sp.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetHeader(title: 'Seat ${widget.index + 1}'),
          Wrap(
            spacing: Sp.s,
            runSpacing: Sp.s,
            children: [
              for (final m in den.members)
                PersonPill(face: DenAvatar(m), name: m.name, selected: m.id == current, onTap: () => choose(m.id)),
              for (final id in seats.whereType<String>().where((id) => id.startsWith('guest:')))
                TagChip(label: seatName(den, id), selected: id == current, onTap: () => choose(id)),
            ],
          ),
          const SizedBox(height: Sp.l),
          LabeledField(
            label: 'Guest name',
            child: TextField(
              maxLength: 60,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(hintText: 'Guest', counterText: ''),
              onChanged: (v) => setState(() => _guest = v.trim()),
              onSubmitted: (_) {
                if (_guest.isNotEmpty) choose('guest:$_guest');
              },
            ),
          ),
          const SizedBox(height: Sp.m),
          FilledButton(onPressed: _guest.isEmpty ? null : () => choose('guest:$_guest'), child: const Text('Seat guest')),
          if (current != null) TextButton(onPressed: () => choose(''), child: const Text('Leave empty')),
        ],
      ),
    );
  }
}
