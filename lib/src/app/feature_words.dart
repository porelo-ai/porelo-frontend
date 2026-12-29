/// The words that explain one installation feature before a person changes it.
class FeatureWords {
  /// Constructor taking the short benefit and the parts of its explanation.
  const FeatureWords({
    required this.line,
    required this.what,
    required this.needed,
    required this.brings,
    required this.takenOut,
    this.needsX86 = false,
  });

  /// What the person gets, in one short line under the name.
  final String line;

  /// What the feature is.
  final String what;

  /// When it is needed and when it can be left out.
  final String needed;

  /// What it needs or installs beside itself.
  final String brings;

  /// What taking it out means for the person's work.
  final String takenOut;

  /// Whether it runs on an x86-64 processor alone, which a VM on a Mac with Apple silicon has not.
  final bool needsX86;

  /// Whether it cannot work on a machine of [kind].
  bool cannotWorkOn(String kind) => needsX86 && kind == 'lima';

  /// Why it cannot work on a machine of [kind], or null where nothing is known against it.
  String? whyNotOn(String kind) =>
      cannotWorkOn(kind) ? 'It does not work in a VM on a Mac: it needs an x86-64 processor.' : null;
}

/// Explanations by the installation entry's feature id; an unknown feature has no explanation.
final Map<String, FeatureWords> featureWords = {
  'forge': const FeatureWords(
    line: 'Keeps the work of your tasks on this machine and builds it here.',
    what:
        'A forge is a server that keeps repositories. This one is a private Forgejo: your tasks push their work to it, '
        'it builds that work, and you decide what goes on.',
    needed:
        'Use it to have the work of your tasks built and looked at here before you send it on to your project\'s '
        'central forge. Without it, tasks work with the central forge directly.',
    brings:
        'It installs Forgejo, a place for built packages, a runner that runs builds, and the adapter Porelo uses to '
        'read them. It also sets this machine up for Porelo where that is not done yet. A VM pool is optional.',
    takenOut:
        'Its local repositories, build records, packages and credentials go. Save work that exists only here first. '
        'Removal is refused while project work has not reached its central forge, while a program uses the forge, '
        'or while a VM pool still needs it.',
  ),
  'gvisor': FeatureWords(
    line: 'Gives each task a kernel of its own, for stronger protection.',
    what:
        'gVisor runs a task\'s container with a kernel of its own, so the agent\'s programs do not use Linux\'s '
        'kernel directly.',
    needed:
        'When you want stronger protection between an agent and this machine. You choose it in the project; '
        'installing it alone changes nothing. Current limit: Porelo accepts it only in projects of the class offline.',
    brings:
        'It needs an x86-64 processor and 500 MiB free under /usr. Under gVisor, a '
        'task port cannot be opened from outside, and reaching the memory limit ends the whole task.',
    takenOut:
        'Removal is refused while gVisor is in use. Stopped tasks keep their files, but tasks that need gVisor cannot '
        'start until it is installed again.',
    needsX86: true,
  ),
  'kvm': const FeatureWords(
    line: 'Lets this machine run virtual machines.',
    what: 'KVM is the part of Linux that runs virtual machines.',
    needed: 'Use it for a VM pool or a build job that creates a VM. Leave it out if this machine does not run VMs.',
    brings:
        'It installs KVM and libvirt, which manages the virtual machines, and sets this machine up for Porelo where '
        'that is not done yet. The processor has to support virtualization, and it has to be switched on.',
    needsX86: true,
    takenOut:
        'Removal stops and disables libvirt but keeps its packages. It is refused while any libvirt VM exists, '
        'while a program uses KVM, or while a VM pool still needs it. KVM that was already here before Porelo stays.',
  ),
  'matrix': const FeatureWords(
    line: 'A chat server on this machine that your tasks talk on.',
    what:
        'A Matrix homeserver is the chat server your tasks talk on. One runs on this machine, behind a gate that '
        'knows people by their login on the machine.',
    needed: 'Use it for task conversations over Matrix on this machine. Leave it out if you do not use Matrix here.',
    brings:
        'It installs the homeserver and its gate in an account of their own, using Podman to run the server in a '
        'container. It also sets this machine up for Porelo where that is not done yet. This server does not '
        'connect to other Matrix servers.',
    takenOut:
        'The homeserver, its gate and its account go, including the conversation database and files in that account. '
        'Back up conversations you want to keep first. Removal is refused while a program uses the feature.',
  ),
  'filter': const FeatureWords(
    line: 'Checks the messages of agents for hidden data.',
    what:
        'The message filter uses fixed rules to check agent messages and incoming messages from peers Porelo does '
        'not vouch for. It looks for encoded data and content that is not plain English prose.',
    needed:
        'Use it when tasks exchange messages. It is not needed to install features that do not exchange messages. '
        'It cannot catch every secret, and it may refuse text that is not English.',
    brings:
        'It installs the message filter package. Porelo recommends it and every message transport depends on it. '
        'It needs no language model.',
    takenOut:
        'The filter package is removed. Agents can then send no messages, and messages from external senders are held '
        'for you. Removal is refused while the filter is in use.',
  ),
  'vm-pool': const FeatureWords(
    line: 'Lends virtual machines to your builds, each one clean again after use.',
    what: 'A pool of virtual machines lets the local forge\'s build jobs borrow a VM for their tests.',
    needed:
        'Use it for workflows that ask for a VM. Leave it out for builds that do not need one; the forge can run '
        'without a pool.',
    brings:
        'It brings Forge and KVM where they are missing. The VMs must fit in the '
        'machine\'s memory allowance for work. If no pool size was set, it creates one Ubuntu VM. Each VM is restored '
        'to its base snapshot after use.',
    needsX86: true,
    takenOut:
        'The pool\'s VMs, snapshots and keys go. Build jobs cannot borrow them after removal. Removal is refused '
        'while a program uses the pool.',
  ),
};
