import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:porelo_contracts_daemon/task_control.dart' as contract;
import 'package:porelo_frontend/client.dart';
import 'package:porelo_frontend/src/app/egress.dart';

import '../support/egress_machine.dart';
import '../support/said.dart';

/// Harm: an unanswered or another agent's reach is presented as this agent's answer.
void main() {
  Task task(String agent, int? start, {String project = 'default'}) => Task.from(
    said(contract.Task.fromJson, <String, dynamic>{
      'name': 'task-$agent-$start',
      'project': project,
      'agent': agent,
      'since': start == null ? '' : DateTime.utc(2000, 1, 1, start).toIso8601String(),
    }),
  );

  test('the latest started agent task in this project supplies the initial agent', () async {
    final machine = EgressMachine()
      ..listed = [task('codex', 2), task('claude', 4), task('', 5), task('pi', null), task('pi', 6, project: 'other')];
    final egress = Egress();
    await egress.lookAt(machine, egressProject(repositoryAgent: 'codex'), repository: 'api');

    expect(machine.asked.single, (project: 'default', repository: 'api', agent: 'claude'));
    expect(egress.agent, 'claude');
    expect(egress.reachable.single.host, 'claude.example.org');
  });

  test('a latest agent no longer installed falls back to the repository agent', () async {
    final machine = EgressMachine()..listed = [task('claude', 1), task('gone', 2)];
    final egress = Egress();
    await egress.lookAt(machine, egressProject(repositoryAgent: 'pi'), repository: 'api');
    expect(machine.asked.single.agent, 'pi');
  });

  test('with no agent known for the project the first installed one is shown at once', () async {
    final machine = EgressMachine()..listed = [task('claude', 1), task('gone', 2)];
    final egress = Egress();
    await egress.lookAt(machine, egressProject(repositoryAgent: 'also-gone'), repository: 'api');
    expect(egress.agent, machine.installed.first.name);
    expect(machine.asked.single.agent, machine.installed.first.name);
    expect(egress.read, isTrue);
  });

  test('the project page takes the agent of its own repository', () async {
    final machine = EgressMachine();
    final egress = Egress();
    await egress.lookAt(machine, egressProject(name: 'checkout', ownAgent: 'pi', repositoryAgent: 'codex'));
    expect(machine.asked.single.agent, 'pi');
  });

  test('one installed agent is taken even when the named agent is gone', () async {
    final machine = EgressMachine()..installed = [egressAgent('claude')];
    final egress = Egress();
    await egress.lookAt(machine, egressProject(repositoryAgent: 'gone'), repository: 'api');
    expect(machine.asked.single.agent, 'claude');
    expect(egress.agent, 'claude');
  });

  test('a refresh keeps the chosen agent despite a newer task', () async {
    final machine = EgressMachine()..listed = [task('claude', 1)];
    final project = egressProject();
    final egress = Egress();
    await egress.lookAt(machine, project);
    await egress.chooseAgent('pi');
    machine.listed = [task('codex', 3)];
    await egress.lookAt(machine, project);
    expect(machine.asked.map((each) => each.agent), ['claude', 'pi', 'pi']);
    expect(egress.reachable.single.host, 'pi.example.org');
  });

  test('an answer read without an agent goes as soon as an agent is shown', () async {
    final machine = EgressMachine()
      ..installed = [egressAgent('codex')]
      ..agentsProblem = const DaemonRefusal('Failed', <String, dynamic>{});
    final project = egressProject();
    final egress = Egress();
    await egress.lookAt(machine, project);
    expect(egress.reachable.single.host, 'codex.example.org');
    machine
      ..agentsProblem = null
      ..installed = [egressAgent('claude'), egressAgent('codex')]
      ..listed = [task('claude', 1)]
      ..hold = true;
    final again = egress.lookAt(machine, project);
    await machine.waitForRequests(2);
    expect(egress.agent, 'claude');
    expect(egress.read, isFalse);
    expect(egress.reachable, isEmpty);
    machine.pending.single.complete();
    await again;
    expect(egress.reachable.single.host, 'claude.example.org');
  });

  test('tasks that could not be read leave the first choice open for the next reading', () async {
    final machine = EgressMachine()
      ..listed = [task('claude', 1)]
      ..tasksProblem = const DaemonRefusal('Failed', <String, dynamic>{});
    final project = egressProject(repositoryAgent: 'codex');
    final egress = Egress();
    await egress.lookAt(machine, project, repository: 'api');
    expect(egress.agent, 'codex');
    machine.tasksProblem = null;
    await egress.lookAt(machine, project, repository: 'api');
    expect(egress.agent, 'claude');
  });

  test('a refresh keeps the agent shown first despite a newly started task', () async {
    final machine = EgressMachine();
    final project = egressProject();
    final egress = Egress();
    await egress.lookAt(machine, project);
    final first = egress.agent;
    final other = machine.installed.last.name;
    expect(other, isNot(first));
    machine.listed = [task(other, 1)];
    await egress.lookAt(machine, project);
    expect(machine.asked.map((each) => each.agent), [first, first]);
  });

  test('another repository project or machine starts from its initial choice', () async {
    final machine = EgressMachine();
    final project = egressProject(name: 'checkout', ownAgent: 'pi', repositoryAgent: 'codex');
    final egress = Egress();
    await egress.lookAt(machine, project);
    await egress.chooseAgent('claude');
    await egress.lookAt(machine, project, repository: 'api');
    expect(egress.agent, 'codex');
    await egress.chooseAgent('claude');
    await egress.lookAt(machine, egressProject(name: 'other', ownAgent: 'pi'));
    expect(egress.agent, 'pi');
    await egress.chooseAgent('claude');
    await egress.lookAt(EgressMachine(), project);
    expect(egress.agent, 'pi');
  });

  test('a late answer for the previous agent cannot overwrite the chosen agent', () async {
    final machine = EgressMachine();
    final egress = Egress();
    await egress.lookAt(machine, egressProject());
    machine.hold = true;
    final before = egress.chooseAgent('claude');
    await machine.waitForRequests(2);
    final after = egress.chooseAgent('pi');
    await machine.waitForRequests(3);
    machine.pending[1].complete();
    await after;
    machine.pending[0].complete();
    await before;
    expect(egress.agent, 'pi');
    expect(egress.reachable.single.host, 'pi.example.org');
    expect(egress.busy, isFalse);
  });

  test('a late repository answer does not end the reading of the current repository', () async {
    final machine = EgressMachine()..hold = true;
    final project = egressProject(name: 'checkout', ownAgent: 'pi', repositoryAgent: 'codex');
    final egress = Egress();
    final before = egress.lookAt(machine, project);
    await machine.waitForRequests(1);
    final after = egress.lookAt(machine, project, repository: 'api');
    await machine.waitForRequests(2);
    machine.pending[0].complete();
    await before;
    expect(egress.agent, 'codex');
    expect(egress.reachable, isEmpty);
    expect(egress.busy, isTrue);
    machine.pending[1].complete();
    await after;
    expect(egress.reachable.single.host, 'codex.example.org');
  });

  test('a choice no longer installed goes back to the named agent, never shown under the old name', () async {
    final machine = EgressMachine();
    final project = egressProject(name: 'checkout', ownAgent: 'pi');
    final egress = Egress();
    await egress.lookAt(machine, project);
    await egress.chooseAgent('claude');
    machine.installed = [egressAgent('pi'), egressAgent('codex')];
    await egress.lookAt(machine, project);
    expect(machine.asked.last.agent, 'pi');
    expect(egress.agent, 'pi');
    expect(egress.reachable.single.host, 'pi.example.org');
  });

  test('a refused refresh clears an earlier answer and keeps the machine message', () async {
    final machine = EgressMachine()..installed = [egressAgent('claude')];
    final project = egressProject();
    final egress = Egress();
    await egress.lookAt(machine, project);
    machine.refusal = const DaemonRefusal('Failed', {'message': 'The agent needs a provider', 'detail': 'less useful'});
    await egress.lookAt(machine, project);
    expect(egress.problem, 'workstation refused it: The agent needs a provider');
    expect(egress.read, isFalse);
    expect(egress.reachable, isEmpty);
    expect(egress.sets, isEmpty);
  });

  test('refusals fall back to detail and then name while ProjectRequired keeps its words', () async {
    final machine = EgressMachine()..installed = [egressAgent('claude')];
    final egress = Egress();
    for (final (refusal, words) in [
      (const DaemonRefusal('Failed', {'detail': 'No provider named'}), 'workstation refused it: No provider named'),
      (const DaemonRefusal('NoSuchAgent'), 'workstation refused it: NoSuchAgent'),
      (const DaemonRefusal('ProjectRequired'), 'No project file was given, and this question takes one.'),
    ]) {
      machine.refusal = refusal;
      await egress.lookAt(machine, egressProject());
      expect(egress.problem, words);
      expect(egress.read, isFalse);
    }
  });

  test('no installed agents ask without an agent and show the machine refusal', () async {
    final machine = EgressMachine()..installed = [];
    final egress = Egress();
    await egress.lookAt(machine, egressProject());
    expect(machine.asked.single.agent, isNull);
    expect(egress.problem, contains('No agent is installed'));
    expect(egress.read, isFalse);
  });

  test('unreadable agents ask without an agent and show the machine answer', () async {
    for (final problem in [
      const FeatureNotSupported('Agents'),
      const DaemonRefusal('Failed'),
      const UnreadableAnswer('Agents did not name its entries'),
    ]) {
      final machine = EgressMachine()
        ..installed = [egressAgent('claude')]
        ..agentsProblem = problem;
      final egress = Egress();
      await egress.lookAt(machine, egressProject());
      expect(machine.asked.single.agent, isNull);
      expect(egress.read, isTrue);
      expect(egress.reachable.single.host, 'claude.example.org');
    }
  });

  test('an unreadable agents list leaves an ambiguous refusal in the machine words', () async {
    final machine = EgressMachine()..agentsProblem = const FeatureNotSupported('Agents');
    final egress = Egress();
    await egress.lookAt(machine, egressProject());
    expect(machine.asked.single.agent, isNull);
    expect(egress.problem, contains('Several agents are installed'));
    expect(egress.read, isFalse);
  });

  test('a machine that refuses its list of agents is named as the reason nothing is known', () async {
    final machine = EgressMachine()..agentsProblem = const DaemonRefusal('Failed');
    final egress = Egress();
    await egress.lookAt(machine, egressProject());
    expect(egress.problem, 'workstation could not say which agents are installed. Refresh asks it again.');
    expect(egress.read, isFalse);
    machine
      ..agentsProblem = null
      ..installed = [egressAgent('claude')]
      ..refusal = const DaemonRefusal('Failed', {'message': 'The agent needs a provider'});
    await egress.lookAt(machine, egressProject());
    expect(egress.problem, 'workstation refused it: The agent needs a provider');
  });

  test('a disconnected machine is not asked for egress and shows no answer', () async {
    final machine = EgressMachine()..agentsProblem = const Disconnected('not connected');
    final egress = Egress();
    await egress.lookAt(machine, egressProject());
    expect(machine.asked, isEmpty);
    expect(egress.read, isFalse);
    expect(egress.problem, contains('not connected'));
  });

  test('a refresh that finds the agent gone never shows its addresses beside the others', () async {
    final machine = EgressMachine()..installed = [egressAgent('claude'), egressAgent('pi')];
    final project = egressProject(ownAgent: 'claude');
    final egress = Egress();
    await egress.lookAt(machine, project);
    expect(egress.reachable.single.host, 'claude.example.org');
    final between = <(String?, int)>[];
    egress.addListener(() => between.add((egress.agent, egress.reachable.length)));
    machine
      ..installed = [egressAgent('pi'), egressAgent('codex')]
      ..tasksHeld = Completer<void>();
    final again = egress.lookAt(machine, project);
    await Future<void>.delayed(Duration.zero);
    expect((egress.agent, egress.reachable.single.host), ('claude', 'claude.example.org'));
    machine.tasksHeld!.complete();
    await again;
    expect(between, isNot(contains((null, 1))));
    expect((egress.agent, egress.reachable.single.host), ('pi', 'pi.example.org'));
  });

  test('an older reading of the agents that fails late never renames the newer refusal', () async {
    final old = Completer<void>();
    final machine = EgressMachine()..agentsHeld.add(old);
    final egress = Egress();
    final first = egress.lookAt(machine, egressProject());
    machine
      ..hold = true
      ..refusal = const DaemonRefusal('Failed', {'message': 'No provider configured'});
    final second = egress.lookAt(machine, egressProject(name: 'other'));
    await machine.waitForRequests(1);
    machine.agentsProblem = const DaemonRefusal('Failed');
    old.complete();
    await first;
    machine.pending.single.complete();
    await second;
    expect(egress.problem, contains('No provider configured'));
  });

  test('a refusal of the groups keeps its own words where the agents could not be named', () async {
    final machine = EgressMachine()
      ..installed = [egressAgent('claude')]
      ..agentsProblem = const DaemonRefusal('Failed')
      ..setsRefusal = const DaemonRefusal('Failed', {'message': ' ', 'detail': 'cannot read the groups'});
    final egress = Egress();
    await egress.lookAt(machine, egressProject());
    expect(egress.problem, contains('cannot read the groups'));
    expect(egress.read, isFalse);
  });

  test('an answer that comes after the page is gone changes nothing', () async {
    final machine = EgressMachine()..hold = true;
    final egress = Egress();
    final asked = egress.lookAt(machine, egressProject());
    await machine.waitForRequests(1);
    egress.dispose();
    machine.pending.single.complete();
    await asked;
    expect(egress.reachable, isEmpty);
  });
}
