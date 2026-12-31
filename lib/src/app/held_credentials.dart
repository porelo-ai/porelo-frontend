import 'package:porelo_frontend/client.dart';

/// Why a subscription sign-in is neither taken over nor carried, before the way that works instead.
const subscriptionNotTaken = 'A subscription sign-in is not taken over, since a copy could not be renewed.';

/// Whether [held], the API keys a machine lists its agents holding, names one of [agent] for [provider].
bool holdsAnApiKey(String agent, String provider, List<ImportableCredential> held) =>
    held.any((each) => each.isApiKey && each.agent == agent && each.provider == provider);

/// Whether [agent] is signed in to [provider] with a subscription: its own files on the machine say it is signed in
/// there, and [held], the API keys the machine lists, names none of it for that provider. A key listed for no
/// provider may be that very one, so it is not taken for a subscription.
bool holdsASubscription(Agent agent, String provider, List<ImportableCredential> held) =>
    agent.found == 'SIGNED_IN' &&
    agent.foundVia == null &&
    agent.foundProvider == provider &&
    !holdsAnApiKey(agent.name, provider, held) &&
    !holdsAnApiKey(agent.name, '', held);

/// What to call the agent named [name] for a person, as [agents] label it.
String labelOf(String name, List<Agent> agents) {
  final label = agents.where((each) => each.name == name).firstOrNull?.label ?? '';
  return label.isEmpty ? name : label;
}
