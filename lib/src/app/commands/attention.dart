import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:porelo_frontend/client.dart';

import '../central_reviews.dart';
import '../forge.dart';
import 'command.dart';

/// Opens a pull request on its host's forge, where its approval and merge are given: never here.
Command openPullRequestCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'pullRequest.open', label: 'Open the pull request', run: run, unavailable: unavailable);

/// Changes a saved forge or removes its local entry through the existing confirmation.
List<Command> forgeRowCommands({
  required String name,
  required VoidCallback change,
  required VoidCallback remove,
  required bool busy,
}) => [
  Command(
    id: 'change',
    label: 'Change its name or token',
    group: name,
    home: Home.forgeRow,
    run: change,
    unavailable: busy ? 'wait for the forge to answer' : null,
  ),
  Command(
    id: 'remove',
    label: 'Remove from this computer',
    group: name,
    home: Home.forgeRow,
    run: remove,
    unavailable: busy ? 'wait for the forge to answer' : null,
  ),
];

Command _attentionRowCommand({
  required String id,
  required String label,
  required VoidCallback run,
  String? unavailable,
}) => Command(id: id, label: label, group: 'Needs you', home: Home.attentionRow, run: run, unavailable: unavailable);

/// Stores the person's forge token on the row's host by the command the host named for it.
Command storeForgeTokenCommand({required String machine, required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(
      id: 'pullRequests.storeToken',
      label: 'Store my forge token on $machine now',
      run: run,
      unavailable: unavailable,
    );

/// Signs an agent in on the row's machine, where a start was refused for want of its sign-in.
Command signInFromNeedsYouCommand({required String machine, required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'signIn.needed', label: 'Sign in on $machine', run: run, unavailable: unavailable);

/// Unlocks the row's host vault, which a read of its pull requests found locked.
Command unlockForPullRequestsCommand({required String machine, required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(
      id: 'pullRequests.unlock',
      label: 'Unlock the vault on $machine',
      run: run,
      unavailable: unavailable,
    );

/// Retries only the homeserver forward named by the row.
Command retryAttentionForwardCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'messages.retryForward', label: 'Try again', run: run, unavailable: unavailable);

/// Creates a project's Git repository, from what needs its Project Admin.
Command createRepositoryCommand({required VoidCallback run, String? unavailable}) => _attentionRowCommand(
  id: 'project.createRepository',
  label: "Create the project's Git repository",
  run: run,
  unavailable: unavailable,
);

/// Leads to where a machine waiting for its first token is given it.
Command giveMachineTokenCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'machine.giveToken', label: 'Go to its token', run: run, unavailable: unavailable);

/// Reads the server's identity from it and keeps it in this computer's vault again, beside what is kept.
Command keepHostIdentityAgainCommand({required String host, required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'host.identity.keep', label: 'Keep it again', run: run, unavailable: unavailable);

/// Replaces the identity this computer's vault keeps for the server with the one the server holds, once confirmed.
Command replaceHostIdentityCommand({required String host, required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(
      id: 'host.identity.replace',
      label: 'Replace the stored identity…',
      run: run,
      unavailable: unavailable,
    );

/// Reads a held message before any release or refusal can be decided.
Command readAttentionMessageCommand({required HeldMessage message, required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(
      id: 'message.read',
      label: message.direction == 'in' ? 'Read it, and decide whether ${message.task} gets it' : 'Read it and decide',
      run: run,
      unavailable: unavailable,
    );

/// Starts the existing grant flow for the credential named by the row.
Command grantAttentionCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'authorization.grant', label: 'Grant it', run: run, unavailable: unavailable);

/// Opens the failed operation's retained output.
Command openAttentionOperationCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'operation.open', label: 'Open what it printed', run: run, unavailable: unavailable);

/// Opens review for the work named by the row without approving it.
Command reviewAttentionWorkCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'work.review', label: 'Review at the gate', run: run, unavailable: unavailable);

/// Acknowledges dropped questions only on their own machine.
Command missedQuestionsSeenCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'questions.seen', label: 'Seen', run: run, unavailable: unavailable);

/// Acknowledges a connection notice only on its own machine.
Command machineNoticeSeenCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'machine.noticeSeen', label: 'Seen', run: run, unavailable: unavailable);

/// Closes a list item's detail dialog without changing the item.
Command closeListDetailsCommand(VoidCallback close) =>
    Command(id: 'list.closeDetails', label: 'Close', group: 'Details', home: Home.openedView, run: close);

/// Answers the row's specific blocked connection, keeping a refusal unavailable.
Command questionDecisionCommand({required bool allow, required VoidCallback run, String? unavailable}) => Command(
  id: allow ? 'question.allow' : 'question.block',
  label: allow ? 'Let it through' : 'Keep it blocked',
  group: 'Work',
  home: Home.tileMenu,
  run: run,
  unavailable: unavailable,
);

/// Opens what is known of one piece of work, from its row's menu: the row's own press selects and folds.
Command seeItsDetailsCommand({required VoidCallback run}) =>
    Command(id: 'work.details', label: 'See its details', group: 'Work', home: Home.tileMenu, run: run);

/// Puts away a question that ran out: it only informs, so it is *Seen*, as everything else that only informs.
Command putAwayQuestionCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'question.putAway', label: 'Seen', run: run, unavailable: unavailable);

/// Puts away a failed operation without opening what it printed.
Command operationSeenCommand({required VoidCallback run, String? unavailable}) =>
    _attentionRowCommand(id: 'operation.seen', label: 'Seen', run: run, unavailable: unavailable);

/// Explicit central forge actions for the project menu and selected request.
List<Command> centralReviewCommands({
  required String project,
  required VoidCallback list,
  required VoidCallback create,
  VoidCallback? read,
  VoidCallback? reviews,
  VoidCallback? submit,
  required CentralReviews actions,
}) {
  void run(VoidCallback? action, {bool write = false}) {
    final reason = write ? actions.unavailable : actions.closedReason;
    if (reason != null) throw ForgeRefused(reason);
    if (action == null) throw const ForgeRefused('Choose a central pull request.');
    action();
  }

  return [
    Command(
      id: 'project.centralPullRequests',
      label: 'Read central pull requests…',
      group: project,
      home: Home.projectMenu,
      unavailableNow: () => actions.closedReason,
      run: () => run(list),
    ),
    Command(
      id: 'centralPullRequest.create',
      label: 'Create a central pull request…',
      group: project,
      home: Home.projectMenu,
      unavailableNow: () => actions.unavailable,
      run: () => run(create, write: true),
    ),
    Command(
      id: 'centralPullRequest.read',
      label: 'Read the pull request',
      group: project,
      home: Home.openedView,
      unavailableNow: () => actions.closedReason,
      unavailable: read == null ? 'Choose a central pull request.' : null,
      run: () => run(read),
    ),
    Command(
      id: 'centralPullRequest.reviews',
      label: 'Read its central reviews',
      group: project,
      home: Home.openedView,
      unavailableNow: () => actions.closedReason,
      unavailable: reviews == null ? 'Choose a central pull request.' : null,
      run: () => run(reviews),
    ),
    Command(
      id: 'centralPullRequest.review',
      label: 'Review on the central forge…',
      group: project,
      home: Home.openedView,
      unavailableNow: () => actions.unavailable ?? (submit == null ? 'Choose a central pull request.' : null),
      run: () => run(submit, write: true),
    ),
  ];
}
