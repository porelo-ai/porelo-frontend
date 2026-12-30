import 'package:material_ui/material_ui.dart';

import '../../app/commands.dart';
import '../../app/organization_source.dart';
import '../../app/shell_model.dart';
import '../facts_page.dart';
import '../page_words.dart';
import '../shell_services.dart';

/// The organizations' page, or with [one] the page of the organization this computer reads: its facts, and what can be
/// done with it.
class OrganizationsFacts extends StatelessWidget {
  /// Constructor taking what the page reads and the places and commands it leads to.
  const OrganizationsFacts({
    required this.services,
    required this.organization,
    required this.opened,
    required this.factsCommands,
    required this.onPlace,
    this.one = false,
    super.key,
  });

  /// What the page renders: the settings, the identity, the highlight.
  final ShellServices services;

  /// The organization this computer reads, or null where there is none.
  final Organization? organization;

  /// What is open over the frame, or null when nothing is.
  final Widget? Function() opened;

  /// The commands the organization's rows offer.
  final List<Command> Function() factsCommands;

  /// Chooses a place, keeping parents open in a phone drawer.
  final void Function(ShellPlace place, bool branch) onPlace;

  /// Whether the page is one organization's, not the list of them.
  final bool one;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([?organization, ?services.identity]),
    builder: (context, _) {
      final organization = this.organization;
      final opened = this.opened();
      if (opened != null) return opened;
      final view = organization?.view;
      final card = view?.myCard;
      final title = one ? view?.name ?? 'Organization' : 'Organizations';
      return FactsPage(
        title: title,
        settings: services.settings,
        highlight: services.shell.highlight,
        // Organizations and one organization's page keep what was read of each apart.
        explanationId: one ? 'organization' : 'organizations',
        explanation: pageWords['organizations']!,
        warnings: [
          ?organization?.problem,
          if (view?.stale ?? false)
            view?.staleWhy?.cause == noTokenGiven
                ? '$noTokenGivenWords These are the last facts read.'
                : 'The store could not be reached; these are the last facts read.',
          ...?view?.notes,
          if (one &&
              view != null &&
              view.isOwner &&
              view.owners.length == 1 &&
              !view.ownersWithBackup.contains(view.me))
            'Only owner, no backup key',
        ],
        path: one ? [(label: 'Organizations', go: () => onPlace(const ShellPlace(Section.organizations), true))] : [],
        busy: organization?.busy ?? false,
        facts: [
          if (one)
            (
              label: 'Last read',
              value: organization?.readAt?.toLocal().toString() ?? 'not read — no organization answered',
              known: organization?.readAt != null,
            ),
          (
            label: 'Working in',
            value:
                view?.name ??
                'None read — ${switch (organization) {
                  Organization(noOrganization: true) => 'this computer reads no Porelo organization yet.',
                  _ => organization?.problem ?? 'no organization is configured',
                }}',
            known: view != null,
          ),
          (
            label: 'Your card',
            value: card == null ? 'not read — no card was read for this person' : '${view!.me} · ${card.standing.name}',
            known: card != null,
          ),
          if (one) ...[
            (
              label: 'Your role',
              value: view == null
                  ? 'not read — no organization answered'
                  : view.isOwner
                  ? 'Organization owner'
                  : view.isOrganizationAdmin
                  ? 'Organization Admin'
                  : 'Project and machine roles are listed on their pages',
              known: view != null,
            ),
            (
              label: 'People',
              value: view == null ? 'not read — no organization answered' : '${view.persons.length}',
              known: view != null,
            ),
            (
              label: 'Projects',
              value: view == null ? 'not read — no organization answered' : '${view.projects.length}',
              known: view != null,
            ),
            (
              label: 'Machines',
              value: view == null ? 'not read — no organization answered' : '${view.hosts.length}',
              known: view != null,
            ),
            (
              label: 'Organization owners',
              value: view == null ? 'not read — no organization answered' : '${view.owners.length}',
              known: view != null,
            ),
            (label: 'Kept in', value: view?.keptIn ?? 'not read — no organization answered', known: view != null),
            (
              label: 'Proposed cards',
              value: 'not read — the organization source does not list proposed cards',
              known: false,
            ),
          ],
        ],
        commands: [
          ...factsCommands().where((command) => one || command.id != 'organization.refresh'),
          if (one &&
              view != null &&
              view.isOwner &&
              view.owners.length == 1 &&
              !view.ownersWithBackup.contains(view.me))
            Command(
              id: 'organization.owners',
              label: 'Look at the organization owners',
              group: 'Organization',
              home: Home.organizationRow,
              run: () => onPlace(
                ShellPlace(
                  Section.organization,
                  organization: view.name,
                  organizationSection: OrganizationSection.owners,
                ),
                false,
              ),
            ),
        ],
        waiting: one
            ? ['Propose a card…', 'Accept a proposed card…', 'Leave ${view?.name ?? 'this organization'}…']
            : ['Join an organization…'],
        primary: view == null ? 'createOrganization' : 'chooseOrganization',
      );
    },
  );
}
