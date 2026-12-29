# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Which projects there are, and asking the machines again

    Background:
        Given a backend with work on it
        And the app is running
        And I go to the work

    Scenario: a project nothing can act on is listed, never left out
        Then the project {'unrecorded'} is listed

    Scenario: what changed elsewhere arrives without anybody asking for it
        When work is started elsewhere in {'checkout'}
        Then the work {'porelo-checkout-elsewhere'} is listed

    Scenario: selecting a project changes nothing about it
        When I select the project {'checkout'}
        Then nothing was asked of the backend about {'checkout'}

    Scenario: a project removed at the machine goes when every machine is asked again
        Given the project {'unrecorded'} is removed at the machine
        When I refresh every machine
        Then the project {'unrecorded'} is not listed

    Scenario: every machine is asked again on its own, as often as chosen
        Given the project {'unrecorded'} is removed at the machine
        When I choose to refresh automatically {'every 30 seconds'}
        And {31} seconds pass
        Then the project {'unrecorded'} is not listed

    Scenario: asking again on its own can be turned off, and that survives a restart
        Given the project {'unrecorded'} is removed at the machine
        When I choose to refresh automatically {'off'}
        And {120} seconds pass
        Then the project {'unrecorded'} is listed
        When the app is restarted
        Then refreshing automatically is off
