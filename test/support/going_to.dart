import 'package:porelo_frontend/client.dart';

/// The same push, whose approved work goes to a target a test names.
extension PushGoingTo on PendingPush {
  /// The copy that goes to [target].
  PendingPush goingTo(WorkTarget? target) => PendingPush(
    name: name,
    commit: commit,
    subject: subject,
    waiting: waiting,
    at: at,
    repository: repository,
    fetch: fetch,
    author: author,
    committer: committer,
    trailers: trailers,
    message: message,
    sourceLevel: sourceLevel,
    riskClass: riskClass,
    target: target,
    protection: protection,
  );
}

/// The same answer to whether work can start, whose work goes to a target a test names.
extension StartGoingTo on Readiness {
  /// The copy that goes to [target], with what is still to be said of the runtime.
  Readiness goingTo(WorkTarget? target, {RuntimeNotice? notice}) => Readiness(
    ready: ready,
    outcome: outcome,
    agent: agent,
    provider: provider,
    credential: credential,
    detail: detail,
    storeCommand: storeCommand,
    importCommand: importCommand,
    loginCommand: loginCommand,
    agentSource: agentSource,
    agentFoundIn: agentFoundIn,
    signedIn: signedIn,
    host: host,
    hostKeys: hostKeys,
    settingsToAllow: settingsToAllow,
    settingsHash: settingsHash,
    file: file,
    commit: commit,
    missing: missing,
    sources: sources,
    checkoutReason: checkoutReason,
    target: target,
    missingForgeCredential: missingForgeCredential,
    addKeyCommand: addKeyCommand,
    runtimeNotice: notice ?? runtimeNotice,
  );
}
