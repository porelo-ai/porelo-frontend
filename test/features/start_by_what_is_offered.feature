# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Starting work asks only what the machine can use

    # Harm: a machine that offers everything loses a step, or its work starts without its gate.
    Scenario: a machine that offers everything is asked everything
        Given a backend with work on it
        And the app is running
        And I go to the work
        And I select the project {'checkout'}
        When I start work in this project
        Then the start has the steps {'Machine & project, Repositories, The task, More options, Check and start'}
        When I start it
        Then the launch had its gate
        And it does not say {'The agent works in an empty folder'}

    # Harm: a credential the work needs cannot be given, though the machine keeps some.
    Scenario: without a gate and with a vault, more credentials are still asked for
        Given a backend that offers {'Vault'} beside the core
        And the app is running
        And I go to the work
        And I select the project {'checkout'}
        When I start work in this project
        Then the start has the steps {'Machine & project, The task, More options, Check and start'}
        When I start it
        Then the launch had no gate
        And nothing beyond the core was asked

    # Harm: several repositories are chosen on a machine that cannot make a checkout of them.
    Scenario: with a gate and without the projects, one repository is chosen
        Given a backend that offers {'Gate'} beside the core
        And the app is running
        And I go to the work
        And the project {'checkout'} has the repositories {'checkout, payments-api, billing'}
        And I select the project {'checkout'}
        When I start work in this project
        Then the start has the steps {'Machine & project, Repositories, The task, Check and start'}
        When I choose the repository {'payments-api'}
        And I choose the repository {'billing'}
        And I start it
        Then the launch was in the repository {'billing'}
        And the launch had its gate
        And nothing beyond the core was asked
