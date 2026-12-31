import 'dart:async';

import '../agent_sign_in.dart';
import 'command.dart';

/// Signs the agent of [signingIn] in on its machine: starts the machine's own login, or has it answer the one that
/// runs, opens a terminal on that machine attached to it, and waits on it. [busy] is why not while something else is
/// out, as a start.
Command signInCommand(SigningIn signingIn, {String? busy}) => Command(
  id: 'work.signIn',
  label: 'Sign in',
  group: 'Work',
  home: Home.openedView,
  run: () => unawaited(signingIn.signIn()),
  unavailableNow: () => busy ?? signingIn.whySignInCannot,
);

/// Imports the API key the machine found in its own agent directory, the first way after it said it holds one.
Command importTheSignInCommand(SigningIn signingIn, {String? busy}) => Command(
  id: 'work.importTheSignIn',
  label: 'Use the API key found on the machine',
  group: 'Work',
  home: Home.openedView,
  run: () => unawaited(signingIn.importTheSignIn()),
  unavailableNow: () => busy ?? signingIn.whyImportCannot,
);

/// Signs the agent in with a sign-in of its own although the machine holds an API key: the second decision, offered only
/// after the machine said so, and only on the person's press.
Command signInAnywayCommand(SigningIn signingIn, {String? busy}) => Command(
  id: 'work.signInAnyway',
  label: 'Sign in anyway, beside the API key found',
  group: 'Work',
  home: Home.openedView,
  run: () => unawaited(signingIn.signIn(force: true)),
  unavailableNow: () => busy ?? signingIn.whySignInAnywayCannot,
  danger: true,
);
