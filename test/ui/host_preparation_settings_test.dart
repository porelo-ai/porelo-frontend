import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_frontend/src/ui/host_preparation_settings.dart';
import 'package:porelo_host/porelo_host.dart';

void main() {
  // Harm: invalid limits reach setup or host service ports override the person's local choices.
  testWidgets('More settings accepts runner limits and distinct local ports only', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final choices = <HostPreparationSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HostPreparationSettingsForm(value: const HostPreparationSettings(), onChanged: choices.add),
          ),
        ),
      ),
    );
    await tester.tap(find.text('More settings'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('host-setting forge_runner_capacity')), '0');
    await tester.ensureVisible(find.text('Use settings'));
    await tester.tap(find.text('Use settings'));
    await tester.pump();
    expect(choices, isEmpty);
    await tester.enterText(find.byKey(const Key('host-setting forge_runner_capacity')), '1');
    await tester.enterText(find.byKey(const Key('host-setting forge_job_cpus')), '1');
    await tester.enterText(find.byKey(const Key('host-setting forge_job_memory')), '768m');
    await tester.enterText(find.byKey(const Key('host-setting matrix_port')), '3000');
    await tester.ensureVisible(find.text('Use settings'));
    await tester.tap(find.text('Use settings'));
    await tester.pump();
    expect(choices, isEmpty);
    await tester.enterText(find.byKey(const Key('host-setting matrix_port')), '8548');
    await tester.ensureVisible(find.text('Use settings'));
    await tester.tap(find.text('Use settings'));
    await tester.pump();
    expect(choices.single.roleSettings, {'forge_runner_capacity': 1, 'forge_job_cpus': 1, 'forge_job_memory': '768m'});
    expect(choices.single.matrixPort, 8548);
  });

  // Harm: a field nobody can see refuses the settings, or a limit nobody can see goes along.
  testWidgets('with the forge off its hidden fields neither refuse nor count', (tester) async {
    final choices = <HostPreparationSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HostPreparationSettingsForm(
              value: const HostPreparationSettings(features: ['matrix', 'filter'], forgeJobCpus: 1),
              onChanged: choices.add,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('More settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Use settings'));
    await tester.tap(find.text('Use settings'));
    await tester.pump();
    expect(choices.single.features, ['matrix', 'filter']);
    expect(choices.single.roleSettings, isEmpty);
  });

  // Harm: the person is asked for a forward to a homeserver the host will not have.
  testWidgets('with Matrix off its port is not asked for', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HostPreparationSettingsForm(
              value: const HostPreparationSettings(features: ['forge', 'filter']),
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('More settings'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('host-setting matrix_port')), findsNothing);
    expect(find.byKey(const Key('host-setting forge_web_port')), findsOneWidget);
  });

  // Harm: a value that stays in a field the forge's going hid refuses the settings with no way to see why.
  testWidgets('a bad value in a field the forge took along does not refuse', (tester) async {
    final choices = <HostPreparationSettings>[];
    Widget form(bool forge) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: HostPreparationSettingsForm(
            value: HostPreparationSettings(
              features: forge ? const ['matrix', 'forge', 'filter'] : const ['matrix', 'filter'],
            ),
            onChanged: choices.add,
          ),
        ),
      ),
    );
    await tester.pumpWidget(form(true));
    await tester.tap(find.text('More settings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('host-setting forge_runner_capacity')), '0');
    await tester.pumpWidget(form(false));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Use settings'));
    await tester.tap(find.text('Use settings'));
    await tester.pump();
    expect(choices, hasLength(1));
    expect(choices.single.roleSettings, isEmpty);
  });

  // Harm: with the forge off, ports nobody can see hold Next for an edit never made, or refuse a visible one.
  test('with the forge off, its hidden ports keep the values in use', () {
    const value = HostPreparationSettings(features: ['matrix', 'filter'], forgeWebPort: 5000, forgeGitPort: 5001);
    expect(HostPreparationSettingsForm.whyNot(value, HostPreparationSettingsForm.textsOf(value)), isNull);
    final edits = {...HostPreparationSettingsForm.textsOf(value), 'matrix_port': '3000'};
    expect(HostPreparationSettingsForm.whyNot(value, edits), contains('not used yet'));
    expect(HostPreparationSettingsForm.read(value, edits).forgeWebPort, 5000);
  });

  // Harm: an edit of the Matrix port, hidden once Matrix was left out, holds Next with no field to put it right.
  test('with Matrix off, a hidden edit of its port neither refuses nor holds', () {
    const value = HostPreparationSettings(features: ['forge', 'filter']);
    final edits = {...HostPreparationSettingsForm.textsOf(value), 'matrix_port': 'not a port'};
    expect(HostPreparationSettingsForm.whyNot(value, edits), isNull);
  });

  // Harm: a host with neither forge nor Matrix cannot be given its number of people, or a refused one goes along.
  testWidgets('the number of people is asked for and counts with none of the features', (tester) async {
    final choices = <HostPreparationSettings>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HostPreparationSettingsForm(
              value: const HostPreparationSettings(features: []),
              onChanged: choices.add,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('More settings'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('host-setting people'));
    expect(field, findsOneWidget);
    for (final (typed, expected) in [('0', null), ('two', null), (' 3 ', 3)]) {
      await tester.enterText(field, typed);
      await tester.ensureVisible(find.text('Use settings'));
      await tester.tap(find.text('Use settings'));
      await tester.pump();
      expect(choices.lastOrNull?.people, expected, reason: typed);
    }
    expect(choices, hasLength(1));
  });

  // Harm: a number of people typed and never used is dropped unsaid, and the host is laid out without it.
  test('a number of people not used yet holds, and one kept fills its field', () {
    const value = HostPreparationSettings(features: [], people: 3);
    final texts = HostPreparationSettingsForm.textsOf(value);
    expect(texts['people'], '3');
    expect(HostPreparationSettingsForm.whyNot(value, texts), isNull);
    expect(HostPreparationSettingsForm.whyNot(value, {...texts, 'people': '4'}), contains('not used yet'));
    expect(HostPreparationSettingsForm.read(value, {...texts, 'people': ''}).people, isNull);
  });

  // Harm: a refusal stays beside a field already put right.
  testWidgets('an edit takes back the refusal of the values before it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HostPreparationSettingsForm(value: const HostPreparationSettings(), onChanged: (_) {}),
          ),
        ),
      ),
    );
    await tester.tap(find.text('More settings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('host-setting forge_runner_capacity')), '0');
    await tester.ensureVisible(find.text('Use settings'));
    await tester.tap(find.text('Use settings'));
    await tester.pump();
    expect(find.text('Runner capacity and job CPUs must be positive integers.'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('host-setting forge_runner_capacity')), '2');
    await tester.pump();
    expect(find.text('Runner capacity and job CPUs must be positive integers.'), findsNothing);
  });
}
