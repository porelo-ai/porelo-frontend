import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/links.dart';
import '../app/session.dart';
import 'tokens.dart';

/// The links of [session] this computer's browser can open. A login's terminal forwards its reply to this
/// computer, so a loopback link there may well open; in a task's terminal it would open this
/// computer's, not the task's, so it is left out.
List<TerminalLink> _offered(Session session) => <TerminalLink>[
  for (final link in session.links)
    if (link.isTheLogin || session.forwardsALoginReply || !link.onlyInsideTheTask) link,
];

/// The web addresses a sign-in's terminal marked as links, each a button in sight, to be opened here with a press —
/// **never on its own**: whoever writes to a terminal would otherwise choose where the browser goes.
class TerminalLinks extends StatelessWidget {
  /// Constructor taking the session whose links these are.
  const TerminalLinks({super.key, required this.session, this.onlyTheLogin = false});

  /// The session whose links these are.
  final Session session;

  /// Whether only a login's own page stands here, the others being in [TerminalLinksButton]'s list: under a terminal
  /// that shares its height with them.
  final bool onlyTheLogin;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final offered = _offered(session);
      // The login's own page first, as the one to press; any other link below it, still
      // offered, because an agent without a redirect needs its own.
      final shown = <TerminalLink>[
        ...offered.where((each) => each.isTheLogin),
        if (!onlyTheLogin) ...offered.where((each) => !each.isTheLogin),
      ];
      if (shown.isEmpty && session.forwarded == null && session.forwardProblem == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: Space.small),
        child: Wrap(
          spacing: Space.small,
          runSpacing: Space.tight,
          children: <Widget>[
            if (session.forwarded case final port?)
              Text(
                'The login’s reply is forwarded from port $port here to ${session.machine.name}, '
                'while this terminal is open.',
                key: const Key('login-reply-forwarded'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (session.forwardProblem case final problem?)
              Text(
                problem,
                key: const Key('login-reply-refused'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            for (final link in shown)
              Tooltip(
                message: '${link.address}',
                child: link.isTheLogin
                    ? FilledButton.icon(
                        key: ValueKey<String>('terminal-link ${link.address}'),
                        onPressed: () => unawaited(openLink(link.address)),
                        icon: const Icon(Icons.login, size: Sizes.rowIcon),
                        label: const Text('Sign in: the reply comes back here'),
                      )
                    : OutlinedButton.icon(
                        key: ValueKey<String>('terminal-link ${link.address}'),
                        onPressed: () => unawaited(openLink(link.address)),
                        icon: const Icon(Icons.open_in_new, size: Sizes.rowIcon),
                        label: Text(
                          session.links.any((each) => each.isTheLogin)
                              ? 'Another link the program printed: ${link.address.host}${link.address.path}'
                              : 'Open ${link.address.host}${link.address.path} in your browser',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
              ),
          ],
        ),
      );
    },
  );
}

/// *Links (9)*: the web addresses a terminal's program marked as links, in a list above the button, so they take no
/// height from the terminal however many there are. Nothing where there is none.
class TerminalLinksButton extends StatelessWidget {
  /// Constructor taking the session whose links these are.
  const TerminalLinksButton({super.key, required this.session});

  /// The session whose links these are.
  final Session session;

  List<TerminalLink> get _listed => _offered(session).where((each) => !each.isTheLogin).toList();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final count = _listed.length;
      if (count == 0) return const SizedBox.shrink();
      return ExcludeFocus(
        child: TextButton(
          key: const Key('terminal-links'),
          // No taller than the words beside it: the line keeps its height with and without links.
          style: TextButton.styleFrom(
            minimumSize: Size.zero,
            padding: const EdgeInsets.symmetric(horizontal: Space.small),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: DefaultTextStyle.of(context).style.copyWith(fontWeight: FontWeight.w600),
          ),
          onPressed: () => unawaited(_open(context)),
          child: Text('Links ($count)'),
        ),
      );
    },
  );

  /// Opens the list with its lower right corner at the button. It holds the keyboard while it is open, so Escape
  /// closes it and never reaches the program.
  Future<void> _open(BuildContext context) {
    final window = Navigator.of(context, rootNavigator: true).context.findRenderObject()! as RenderBox;
    final button = context.findRenderObject()! as RenderBox;
    final at = button.localToGlobal(Offset.zero, ancestor: window) & button.size;
    final themes = InheritedTheme.capture(from: context, to: Navigator.of(context, rootNavigator: true).context);
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close the links',
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (context, _, _) => themes.wrap(
        Stack(
          children: <Widget>[
            Positioned(
              right: window.size.width - at.right,
              bottom: window.size.height - at.top + Space.tight,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (at.right - Space.normal).clamp(0, Sizes.heldCopyWhole),
                  maxHeight: (at.top - Space.wide).clamp(0, double.infinity),
                ),
                child: _LinkList(session: session, listed: () => _listed),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The addresses in full, the newest first, each to open here or to copy.
class _LinkList extends StatelessWidget {
  const _LinkList({required this.session, required this.listed});

  final Session session;
  final List<TerminalLink> Function() listed;

  @override
  Widget build(BuildContext context) => Material(
    key: const Key('terminal-links-list'),
    elevation: 6,
    borderRadius: BorderRadius.circular(Radii.small),
    clipBehavior: Clip.antiAlias,
    child: ListenableBuilder(
      listenable: session,
      builder: (context, _) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: Space.small),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            for (final link in listed().reversed)
              Row(
                key: ValueKey<Uri>(link.address),
                children: <Widget>[
                  Expanded(
                    child: Tooltip(
                      message: 'Open in your browser',
                      child: TextButton.icon(
                        key: ValueKey<String>('terminal-link ${link.address}'),
                        style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                        onPressed: () {
                          Navigator.of(context).pop();
                          unawaited(openLink(link.address));
                        },
                        icon: const Icon(Icons.open_in_new, size: Sizes.rowIcon),
                        label: Text('${link.address}'),
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey<String>('terminal-link-copy ${link.address}'),
                    tooltip: 'Copy the address',
                    onPressed: () => unawaited(copyToClipboard('${link.address}')),
                    icon: const Icon(Icons.copy_outlined, size: Sizes.rowIcon),
                  ),
                  const SizedBox(width: Space.small),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}
