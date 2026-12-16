import 'dart:async';

import 'package:den_core/den_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:phosphor_flutter/phosphor_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app/app_state.dart';
import '../../../design/layout.dart';
import '../../../design/sheet.dart';
import '../../../design/tokens.dart';
import '../../../design/widgets.dart';
import '../../../design/words.dart';
import '../../../platform/capabilities.dart';
import '../../../platform/cloud_account.dart';
import '../../../platform/sync/hub_api.dart';
import '../../../platform/sync/hub_client.dart';
import '../../../platform/sync/pairing.dart';
import '../../../platform/web/web_app.dart';
import '../state/trust_actions.dart';
import '../words/sitter.dart';
import 'person_sheets.dart' show sheetPadding;
import 'quick_add_sheet.dart';
import 'sitter_sheet.dart';

/// Invites someone (Invite.dc.html): a one-time link and four words for one person, sent
/// through the share sheet. They open it and are in as themselves at once (the invite carries a
/// key this phone made, good for a day; Today says when they're in, with That wasn't them), or,
/// with Let them in right away off, a parent lets them in with one tap on Today. [memberId]
/// chooses who it's for; without it the sheet asks.
Future<void> showInviteSheet(BuildContext context, {String? memberId, bool shared = false}) => showDenSheet<void>(
  context,
  builder: (_) => InviteSheet(memberId: memberId, shared: shared),
);

class InviteSheet extends StatefulWidget {
  const InviteSheet({super.key, this.memberId, this.now, this.shared = false});

  final String? memberId;

  /// The clock for when the invite stops working; tests pass a fixed time.
  final DateTime Function()? now;

  /// An invite for a shared display, which names nobody (Settings, Kitchen screen).
  final bool shared;

  @override
  State<InviteSheet> createState() => _InviteSheetState();
}

enum _Sent { not, shared, copied }

class _InviteSheetState extends State<InviteSheet> {
  late String? _for = widget.memberId;
  InviteMessage? _message;
  String? _error;
  bool _loading = false;
  _Sent _sent = _Sent.not;
  String? _shareError;
  PairingService? _pairing;

  /// Whoever opens it is let in at once ("Let them in right away"), or a parent approves them.
  bool _letIn = false;
  int _request = 0;
  bool _sending = false;
  bool _mayHaveShared = false;

  // Parents can manage everyone and sitters have temporary access. Ask before
  // admitting those devices unless the inviting parent explicitly opts in.
  bool _defaultFor(Member? person) => person?.role == Role.adult || person?.role == Role.kid;

  bool _allowed(AppState app) {
    if (!app.allowsTrust(DenAction.manageFamily)) return false;
    return widget.shared || app.memberById(_for)?.accessEndedOn(app.today) == false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final pairing = Pairing.of(context);
    if (pairing == _pairing) return;
    _pairing = pairing;
    _letIn = _defaultFor(DenScope.read(context).memberById(_for));
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    final app = DenScope.read(context);
    final allowed = _allowed(app);
    final before = !_mayHaveShared && !_sending ? _message : null;
    final trust = context.trustActions;
    setState(() {
      _loading = allowed;
      _mayHaveShared = false;
      _sending = false;
      _error = null;
      _message = null;
      _sent = _Sent.not;
      _shareError = null;
    });
    // An invite made for this sheet and never sent lets nobody in once it's replaced.
    final unsent = before?.inviteKey;
    if (unsent != null) unawaited(trust.withdrawInvite(unsent).catchError((Object _) {}));
    if (!allowed) return;
    try {
      final message = await _pairing!.createInvite(memberId: widget.shared ? null : _for, letIn: _letIn);
      // A different recipient may have been chosen while the hub was signing.
      if (!mounted || request != _request || !_allowed(app)) {
        final key = message.inviteKey;
        if (key != null) unawaited(trust.withdrawInvite(key).catchError((Object _) {}));
        return;
      }
      setState(() {
        _message = message;
        _loading = false;
      });
    } on PairingException catch (e) {
      if (mounted && request == _request) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  void _choose(String member) {
    if (member == _for) return;
    _for = member;
    _letIn = _defaultFor(DenScope.read(context).memberById(member));
    _load();
  }

  void _setLetIn(bool on) {
    if (on == _letIn) return;
    setState(() => _letIn = on);
    _load();
  }

  Future<void> _add() async {
    final id = await showQuickAddSheet(context);
    if (mounted && id != null) _choose(id);
  }

  // Invoke platform sharing directly from the gesture, including on Safari.
  Future<void> _email(InviteMessage message) async {
    final app = DenScope.read(context);
    final network = app.network;
    if (network == null || _sending || message.letsIn || !_allowed(app)) return;
    String address = '';
    final recipient = await showDialog<String>(
      context: context,
      builder: carryScope(context, (ctx) => AlertDialog(
        title: const Text('Email invitation'),
        content: TextField(
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          maxLength: 254,
          decoration: const InputDecoration(
            labelText: 'Email address',
            helperText: 'You approve their device on Today.',
            helperMaxLines: 2,
          ),
          onChanged: (v) => address = v.trim(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, address), child: const Text('Send')),
        ],
      )),
    );
    if (!mounted || recipient == null || !identical(_message, message) || !_allowed(app) || !identical(network, app.network)) {
      return;
    }
    setState(() {
      _sending = true;
      _shareError = null;
    });
    try {
      await HubApi(
        network,
      ).send('POST', '/api/v1/invites/email', secure: true, body: {'email': recipient, 'words': message.words.join(' ')});
      if (mounted) showNote(context, 'Invitation sent to $recipient');
    } on HubException catch (e) {
      if (mounted) setState(() => _shareError = e.message);
    } on Object {
      if (mounted) setState(() => _shareError = 'Email not confirmed. Try sharing the link.');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _send(InviteMessage message, {Rect? origin, bool copy = false}) async {
    if (_sending || !_allowed(DenScope.read(context)) || !identical(message, _message)) return;
    if (message.expires <= (widget.now ?? DateTime.now)().millisecondsSinceEpoch) {
      setState(() {}); // Show the renewal action after the phone wakes.
      return;
    }
    final request = _request;
    setState(() {
      _sending = true;
      _shareError = null;
    });
    var sent = _Sent.not;
    String? failure;
    bool uncertain = false;
    try {
      if (copy) {
        await Clipboard.setData(ClipboardData(text: message.text));
        sent = _Sent.copied;
      } else if (Capabilities.web) {
        final outcome = await WebApp.share(message.text);
        if (outcome == ShareOutcome.failed) failure = "Couldn't open the share sheet. Copy the invite instead.";
        if (outcome == ShareOutcome.shared) sent = _Sent.shared;
        if (outcome == ShareOutcome.copied) sent = _Sent.copied;
      } else {
        final result = await SharePlus.instance.share(
          ShareParams(text: message.text, subject: 'Join us on Den', sharePositionOrigin: origin),
        );
        if (result.status == ShareResultStatus.success) sent = _Sent.shared;
        if (result.status == ShareResultStatus.unavailable) {
          uncertain = true;
          failure = "Den couldn't confirm sharing. You can copy the invite.";
        }
      }
    } catch (_) {
      failure = copy ? "Couldn't copy. Try Send invite." : "Couldn't share. Copy the invite instead.";
    }
    if (!mounted || request != _request) return;
    setState(() {
      _sending = false;
      _mayHaveShared = _mayHaveShared || uncertain || sent != _Sent.not;
      _sent = sent;
      _shareError = failure;
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch(const {});
    final c = context.colors;
    final t = context.text;
    final member = app.memberById(_for);
    if (!app.allowsTrust(DenAction.manageFamily)) {
      return Padding(
        padding: sheetPadding,
        child: Text('Invite from a parent’s own device.', style: t.body(c.ink)),
      );
    }
    final people = [
      for (final m in app.den.members)
        if (m.id != app.me?.id && !m.accessEndedOn(app.today)) m,
    ];
    final title = widget.shared ? 'Invite a shared display' : (member == null ? 'Invite someone' : 'Invite ${member.name}');
    final children = <Widget>[SheetHeader(title: title)];

    if (!widget.shared && widget.memberId == null) {
      children.addAll([
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: DenLayout.headingInset),
          child: Text('Who is it for?', style: t.meta(c.ink2)),
        ),
        const SizedBox(height: Sp.s),
        Wrap(
          spacing: Sp.s,
          runSpacing: Sp.s,
          children: [
            for (final m in people)
              PersonPill(
                face: DenAvatar(m, size: 32),
                name: m.name,
                selected: m.id == _for,
                onTap: _sending ? null : () => _choose(m.id),
              ),
            OutlinedButton.icon(
              onPressed: _sending ? null : _add,
              icon: const Icon(PhosphorIconsBold.plus, size: 18),
              label: const Text('Add someone'),
            ),
          ],
        ),
        const SizedBox(height: Sp.l),
      ]);
    }

    if (!widget.shared && _for != null && !_allowed(app)) {
      children.add(member == null ? Text('Choose another person.', style: t.body(c.ink2)) : AccessEndedNotice(member: member));
      return SingleChildScrollView(
        padding: sheetPadding,
        child: Column(children: children),
      );
    }

    if (!widget.shared && member != null) {
      if (member.role == Role.guest) {
        children.add(
          TextButton(
            onPressed: _sending ? null : () => showUntilSheet(context, member),
            child: Text('Sitter access · ${untilWords(member, app.formats, app.today)}'),
          ),
        );
      }
      if (member.role == Role.parent) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(bottom: Sp.s),
            child: Text('Only send this to ${member.name}. This invite gives parent access.', style: t.body(c.ink2)),
          ),
        );
      }
      children.addAll([
        GroupCard(
          child: SwitchLine(
            label: 'Let them in right away',
            detail: _letIn
                ? "No approving: they're in when they open it. Good for a day, on one phone or tablet."
                : 'You approve them on Today once they open it.',
            value: _letIn,
            onChanged: _loading || _sending || (_mayHaveShared && _message?.inviteKey != null) ? null : _setLetIn,
            reason: _loading ? 'Making the invite' : null,
          ),
        ),
        const SizedBox(height: Sp.l),
      ]);
    }

    final message = _message;
    if (_loading) {
      children.add(
        Padding(
          padding: const EdgeInsets.all(Sp.l),
          child: Text('Making the invite', style: t.body(c.ink2)),
        ),
      );
    } else if (_error != null) {
      children.add(_NoInvite(message: _error!, onRetry: _load));
    } else if (message != null) {
      children.addAll(_invite(context, message, member));
    }
    return SingleChildScrollView(
      padding: sheetPadding,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }

  List<Widget> _invite(BuildContext context, InviteMessage message, Member? member) {
    final c = context.colors;
    final t = context.text;
    final now = (widget.now ?? DateTime.now)();
    final expired = message.expires <= now.millisecondsSinceEpoch;
    final until = DateFormat(
      message.letsIn ? "EEEE 'at' h:mm a" : 'EEEE',
    ).format(DateTime.fromMillisecondsSinceEpoch(message.expires));
    final who = member?.name ?? (widget.shared ? 'the display' : 'them');
    return [
      GroupCard(
        padding: const EdgeInsets.all(DenLayout.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text("The message they'll get", style: t.meta(c.ink2)),
            const SizedBox(height: Sp.s),
            Text(message.text, style: t.body(c.ink)),
            const SizedBox(height: Sp.m),
            const RowRule(),
            const SizedBox(height: Sp.m),
            Text(expired ? 'This code ran out' : 'Their code, good until $until, once', style: t.meta(c.ink2)),
            const SizedBox(height: Sp.xs),
            SelectableText(message.code, style: t.sheetTitle(expired ? c.ink3 : c.ink).copyWith(fontSize: 24)),
          ],
        ),
      ),
      const SizedBox(height: Sp.l),
      if (expired)
        OutlinedButton(onPressed: _load, child: const Text('Make a new invite'))
      else if (_sent == _Sent.not) ...[
        LayoutBuilder(
          builder: (context, constraints) {
            final send = Builder(
              builder: (button) => FilledButton.icon(
                onPressed: _sending
                    ? null
                    : () {
                        final box = button.findRenderObject() as RenderBox?;
                        _send(message, origin: box == null ? null : box.localToGlobal(Offset.zero) & box.size);
                      },
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
                icon: const Icon(PhosphorIconsBold.export, size: 22),
                label: const Text('Send invite'),
              ),
            );
            final copy = OutlinedButton(
              onPressed: _sending ? null : () => _send(message, copy: true),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(56)),
              child: const Text('Copy'),
            );
            if (constraints.maxWidth < 300 || MediaQuery.textScalerOf(context).scale(16) > 20) {
              return Column(
                children: [
                  send,
                  const SizedBox(height: Sp.s),
                  copy,
                ],
              );
            }
            return Row(
              children: [
                Expanded(flex: 2, child: send),
                const SizedBox(width: Sp.s),
                Expanded(child: copy),
              ],
            );
          },
        ),
        if (validCloudOrigin(cloudOrigin) && !widget.shared && !message.letsIn && message.link.isScheme('https'))
          TextButton.icon(
            onPressed: _sending ? null : () => _email(message),
            icon: const Icon(PhosphorIconsRegular.envelope),
            label: const Text('Email invitation'),
          ),
        if (_shareError != null) ...[const SizedBox(height: Sp.s), Text(tidy(_shareError!), style: t.meta(c.destructive))],
      ] else
        GroupCard(
          padding: const EdgeInsets.all(DenLayout.cardPadding),
          child: Semantics(
            liveRegion: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(_sent == _Sent.copied ? PhosphorIconsBold.check : PhosphorIconsRegular.clock, size: 22, color: c.ink),
                const SizedBox(width: Sp.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _sent == _Sent.copied ? 'Copied. Paste it into a message to $who.' : 'Waiting for $who to open it',
                        style: t.rowTitle(c.ink),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tidy(
                          message.letsIn
                              ? "They're in as soon as they open it. Today says so, in case it wasn't them."
                              : "You'll get one tap on Today to let them in.",
                        ),
                        style: t.meta(c.ink2),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}

/// No invite could be made: why, and the way out. Without a hub, a phone can still add a
/// device in the same room from Advanced.
class _NoInvite extends StatelessWidget {
  const _NoInvite({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final nearby = !Capabilities.web;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ErrorState(message: message, actionLabel: 'Try again', onAction: onRetry),
        if (nearby)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                GoRouter.of(context).push('/settings/advanced/hub/nearby');
              },
              child: const Text('Add a device in the same room'),
            ),
          ),
      ],
    );
  }
}
