import '../app/shell_model.dart';

/// What a page is and what a person does there, part by part.
typedef PageWords = List<({String title, String words})>;

/// The name a page opened over the frame keeps its explanation under.
String openedPageId(Opened opened) => switch (opened) {
  NothingOpened() => 'nothing',
  WorkOpened() => 'work-item',
  OperationOpened() => 'operation',
  GateOpened() => 'gate',
  EgressOpened() => 'egress',
  BackupsOpened() => 'backups',
  OperationsOpened() => 'operations',
  ReviewOpened() => 'review',
  LogOpened() => 'log',
};

/// The name a machine's section keeps its explanation under.
String machineSectionPageId(MachineSection section) => 'machine-${section.name}';

/// The words of the pages, by the name each is kept under.
const Map<String, PageWords> pageWords = {
  'cards': [
    (
      title: 'What is My cards & keys?',
      words:
          'Your card says who you are to your machines and your organization; your key signs for you. '
          'Change my key… replaces the key, and your card with it.',
    ),
  ],
  'machineWithoutPorelo': [
    (
      title: "What is a machine's page?",
      words: 'One machine: what waits for you there, whether it can run work and what to do about it.',
    ),
  ],
  'machine': [
    (
      title: "What is a machine's page?",
      words:
          'One machine: what waits for you there, whether it can run work and what to do about it, and what it holds at '
          'a glance. Its sections go further: Tasks, Projects, Credentials, Agents & providers, Health and '
          'Installation.',
    ),
  ],
  'machine-tasks': [
    (
      title: 'What is Tasks?',
      words:
          "This machine's tasks, running or stopped. Open one to see it and act on it; Running shows the terminals "
          'of its running work.',
    ),
  ],
  'machine-projects': [
    (
      title: 'What is Projects?',
      words:
          'The projects on this machine. Open one to see its repositories, and to start work on it. On a '
          "machine of an organization, its Machine Admin also puts one of the organization's projects on it here.",
    ),
  ],
  'machine-vault': [
    (
      title: 'What is the Vault?',
      words:
          "The entries this machine's vault keeps for its work, never shown, and the devices that open it. Make, "
          'open or shut the vault from here.',
    ),
  ],
  'machine-credentials': [
    (
      title: 'What is Credentials?',
      words:
          "What this machine's work signs in with: what its vault keeps, and what lies outside it, in a file, the ssh "
          'agent or a variable. No secret is shown, copied or logged. A key or a token reaches everything its owner '
          'can: a restricted, read-only token is enough to fetch a repository. What one can be used for goes by its '
          'kind; what this very one is allowed to do, only its forge knows.',
    ),
  ],
  'machine-agents': [
    (
      title: 'What is Agents & providers?',
      words: 'The coding agents installed on this machine, with their versions, and the providers they sign in to.',
    ),
  ],
  'machine-health': [
    (
      title: 'What is Health?',
      words:
          'Whether this machine can run work: each part it checks, and what is missing or not fine. Check it again '
          'from here.',
    ),
  ],
  'machine-installation': [
    (
      title: 'What is Installation?',
      words:
          'What this machine has of Porelo: what each feature gives you, how it stands and who uses it. The i beside a '
          'feature explains when you need it. Install and Take out first show what they will do. A feature that stood '
          'there before Porelo stays.',
    ),
  ],
  'machine-console': [
    (
      title: 'What is SSH Console?',
      words:
          'A shell on this machine in a terminal in this window, as your own account, by the key your agent holds '
          'for it and the host key it was pinned with. A person listed as this machine\'s admin can switch it to root, '
          'whose login takes the keys of exactly those admins. Nothing is typed into a form of the window.',
    ),
  ],
  'organization-project': [
    (
      title: "What is an organization's project?",
      words:
          'One project of your organization: its repositories, each with the machines it is on, your own computer among '
          'them, and its members with their roles. Get the project on this machine to work on it here. A Project Admin '
          'changes it, and a Machine Admin puts it on a machine of the organization or takes it off.',
    ),
  ],
  'organizations': [
    (
      title: 'What is the Porelo organization?',
      words:
          'Who manages it, its people with their cards, its projects with their members, and its machines. '
          'Porelo asks it whom to trust before anyone gets onto a machine.',
    ),
  ],
  'project': [
    (
      title: "What is a project's page on a machine?",
      words:
          'One project on this machine: which of its repositories are here, how each stands against the forge, and '
          'which are not here. Your own computer copies a repository at the first start in it. What can be done with '
          'the project stands in its menu.',
    ),
  ],
  'own-project': [
    (
      title: "What is your own project's page?",
      words:
          'One project of your own, in no organization: its repositories and where each comes from. '
          'What can be done with it stands in its menu, and its work under Work.',
    ),
  ],
  'forge': [
    (
      title: "What is a forge's page?",
      words:
          "The repositories you reach on this forge. A repository's menu opens its project, opens it at the "
          'forge, works on it in the Default project, or shows the changes waiting in it.',
    ),
  ],
  'work-item': [
    (
      title: 'What is a piece of work?',
      words: 'One task: what it does, where it runs, and what waits for you. Close it to go back.',
    ),
    (
      title: 'What are Drafts?',
      words:
          'Pictures the task showed you, newest first, as Porelo kept them. Click one to open a copy in your image '
          'viewer; a drawing opens as a picture this window made of it.',
    ),
  ],
  'operation': [
    (
      title: 'What is an operation?',
      words: 'One thing the window did for you, such as setting up a machine: every line it printed, and how it ended.',
    ),
  ],
  'operations': [
    (
      title: 'What is Operations?',
      words: 'What this window ran for you, in this session or on this machine. Open one to read its lines.',
    ),
  ],
  'gate': [
    (
      title: 'What is the gate?',
      words: "The agents' pushes that wait for a person before they leave the machine. Open one to review it.",
    ),
  ],
  'review': [
    (
      title: 'What is a review?',
      words: 'One push waiting at the gate: read its changes, copy the diff, then forward it or drop the request.',
    ),
  ],
  'egress': [
    (
      title: 'What is Egress?',
      words: "Where this machine's work may reach on the network, and what it tried that was not allowed.",
    ),
  ],
  'backups': [
    (
      title: 'What is Backups?',
      words: "The backups recorded of a project's repositories on this machine: restore from one, or remove one.",
    ),
  ],
  'log': [(title: 'What is a log?', words: 'The lines a task writes, as they come. Close it to go back.')],
};

/// The name the Machine Admins page of a machine an organization's card names keeps its explanation under.
const machineAdminsPageId = 'machine-admins';

/// The words of the Machine Admins of a machine an organization's card names.
const PageWords machineAdminsWords = [
  (
    title: 'What is Machine Admins?',
    words:
        "Who administers this machine for the organization. A Machine Admin names another one here, and makes a "
        'backup key.',
  ),
];
