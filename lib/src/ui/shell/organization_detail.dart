import 'package:flutter/foundation.dart' show VoidCallback;

import '../../app/shell_model.dart';
import '../page_explanation.dart' show LeafPathStep;

/// Where an organization's detail page goes back to: [from] where it still stands, else [fallback]. An organization
/// removed or replaced since opening, whose name [organization] is now, cannot remain an ancestor.
ShellPlace organizationDetailOrigin(ShellPlace? from, ShellPlace fallback, String? organization) {
  if (from == null) return fallback;
  if (from.section == Section.organization && from.organization != organization) return fallback;
  return from;
}

/// The way back from an organization's detail page: the list it was opened from, through [choose] to the place a step
/// names, and [back] for the last step.
List<LeafPathStep> organizationDetailPath(
  ShellPlace? from,
  ShellPlace fallback,
  VoidCallback back, {
  required String? organization,
  required void Function(ShellPlace place, bool branch) choose,
}) {
  final origin = organizationDetailOrigin(from, fallback, organization);
  if (origin.section != Section.organization) return [(label: origin.section.label, go: back)];
  return [
    (label: 'Organizations', go: () => choose(const ShellPlace(Section.organizations), true)),
    (
      label: origin.organization ?? 'Organization',
      go: () => choose(ShellPlace(Section.organization, organization: origin.organization), true),
    ),
    if (origin.organizationSection case final section?) (label: section.label, go: back),
  ];
}
