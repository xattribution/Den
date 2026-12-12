import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';

import '../../../app/app_state.dart';
import '../../../design/motion.dart';
import '../../../design/sheet.dart';
import '../../../design/tokens.dart';
import '../../../design/widgets.dart';
import '../state/points_model.dart';
import '../state/reward_actions.dart';

/// Every fifth level starts a new chapter. No sibling ranking or points issued here.
String rankName(int level) {
  const names = ['Starter', 'Helper', 'Builder', 'Guide', 'Champion'];
  final chapter = (level - 1) ~/ names.length + 1;
  return '${names[(level - 1) % names.length]}${chapter == 1 ? '' : ' $chapter'}';
}

class AchievementTrack extends StatelessWidget {
  const AchievementTrack({super.key, required this.member, required this.summary, required this.step});
  final Member member;
  final PointsSummary summary;
  final int step;

  @override
  Widget build(BuildContext context) {
    final rank = summary.achievement(member.id, step);
    if (rank == null) return const SizedBox.shrink();
    final c = context.colors;
    final t = context.text;
    final reduced = DenMotion.reduced(context);
    final earned = summary.earned[member.id] ?? 0;
    final first = rank.level - ((rank.level - 1) % 5);
    final color = c.marker(member.marker);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Level ${rank.level} · ${rankName(rank.level)}', style: t.label(c.ink)),
        const SizedBox(height: Sp.m),
        Row(
          children: [
            for (var i = first; i < first + 5; i++) ...[
              if (i > first)
                Expanded(
                  child: TweenAnimationBuilder<double>(
                    duration: reduced ? Duration.zero : DenMotion.uiSettle,
                    curve: Curves.easeOutCubic,
                    tween: Tween(
                      end: i <= rank.level
                          ? 1.0
                          : i == rank.level + 1
                          ? rank.progress / step
                          : 0.0,
                    ),
                    builder: (_, value, child) =>
                        LinearProgressIndicator(value: value, color: color, backgroundColor: c.fill, minHeight: 5),
                  ),
                ),
              Semantics(
                label: 'Level $i, ${rankName(i)}, ${(i - 1) * step} stars',
                excludeSemantics: true,
                child: AnimatedContainer(
                  duration: reduced ? Duration.zero : DenMotion.uiSettle,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: i <= rank.level ? color : c.fill),
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  child: Icon(
                    i < rank.level
                        ? PhosphorIconsBold.check
                        : i == rank.level
                        ? PhosphorIconsFill.medal
                        : PhosphorIconsRegular.flag,
                    size: 18,
                    color: i <= rank.level ? c.onMarker : c.ink2,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: Sp.s),
        Text('$earned earned · ${rank.left} to ${rankName(rank.level + 1)}', style: t.meta(c.ink2)),
      ],
    );
  }
}

void showLevels(BuildContext context, int step) {
  showDenSheet<void>(context, builder: (_) => _LevelSettings(initial: step));
}

class LadderSection extends StatelessWidget {
  const LadderSection({super.key, required this.summary});
  final PointsSummary summary;
  @override
  Widget build(BuildContext context) {
    final app = context.watch(pointsReads);
    final step = app.den.family?.ladderStep ?? 10;
    final edit = app.allows(DenAction.manageFamily);
    final people = [
      for (final m in app.den.members)
        if (m.isKid && (edit || m.id == app.me?.id)) m,
    ];
    if (!edit && (step == 0 || people.isEmpty)) return const SizedBox.shrink();
    return DenSection(
      title: 'Achievements',
      trailing: edit ? SectionLink('Levels', onTap: () => showLevels(context, step)) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (step == 0)
            const EmptyState(compact: true, message: 'Levels are off. Stars still work.')
          else if (people.isEmpty)
            const EmptyState(compact: true, message: 'Kids level up by earning chore stars.')
          else ...[
            ...ruled([
              for (final m in people)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Sp.m),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          DenAvatar(m),
                          const SizedBox(width: Sp.s),
                          Expanded(child: Text(m.name, style: context.text.rowTitle(context.colors.ink))),
                        ],
                      ),
                      const SizedBox(height: Sp.s),
                      AchievementTrack(member: m, summary: summary, step: step),
                    ],
                  ),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.only(bottom: Sp.m),
              child: Text(
                'Chore and step stars count. Spending them keeps your level.',
                style: context.text.meta(context.colors.ink2),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LevelSettings extends StatefulWidget {
  const _LevelSettings({required this.initial});
  final int initial;
  @override
  State<_LevelSettings> createState() => _LevelSettingsState();
}

class _LevelSettingsState extends State<_LevelSettings> {
  late bool enabled = widget.initial != 0;
  late int step = enabled ? widget.initial : 10;
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final app = context.watch(pointsReads);
    final points = context.view(const PointsModel());
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SheetHeader(title: 'Levels'),
          SwitchLine(
            label: 'Show achievements',
            detail: 'Recalculates levels for everyone. Balances stay the same.',
            value: enabled,
            onChanged: (v) => setState(() => enabled = v),
          ),
          DenReveal(
            visible: enabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('$step stars per level', style: context.text.label(context.colors.ink)),
                Slider(
                  value: step.toDouble(),
                  min: 1,
                  max: 100,
                  divisions: 99,
                  label: '$step',
                  onChanged: (v) => setState(() => step = v.round()),
                ),
                for (final m in app.den.members.where((m) => m.isKid))
                  NavRow(
                    label: m.name,
                    leading: DenAvatar(m),
                    value: 'Level ${points.achievement(m.id, step)!.level}',
                    chevron: false,
                    onTap: null,
                  ),
              ],
            ),
          ),
          const SizedBox(height: Sp.m),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    setState(() => busy = true);
                    final ok = await attempt(context, () => context.rewardActions.setLevelStep(enabled ? step : 0));
                    if (!context.mounted) return;
                    if (ok) {
                      Navigator.pop(context);
                    } else {
                      setState(() => busy = false);
                    }
                  },
            child: const Text('Save levels'),
          ),
        ],
      ),
    );
  }
}
