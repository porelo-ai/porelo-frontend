# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Adding a machine from the window

    Background:
        Given a backend with work on it
        And the app is running
        And I go to the work

    # Harm: a connection another program owns is raised a second time here, or cut by this window.
    Scenario: a machine another program connects is added by its socket and its name alone
        When I start watching another machine
        And the forwarded socket is {'/tmp/porelo-build.sock'}
        And I go on
        And I say it is called {'the build machine'}
        And I add the machine
        Then the machine {'the build machine'} is watched through {'/tmp/porelo-build.sock'}
        And nothing was raised for {'the build machine'}

    # Harm: a machine that was named and then left stands on the list all the same.
    Scenario: a wizard that is left adds nothing
        When I start watching another machine
        And the forwarded socket is {'/tmp/porelo-build.sock'}
        And I go on
        And I say it is called {'the build machine'}
        And I leave adding it
        Then the machine {'the build machine'} is no longer watched

    # Harm: a machine stands on the list that nothing can ever reach, since where it is was forgotten.
    Scenario: a machine whose adding was left is gone on with where it is reached
        When I start watching another machine
        And the forwarded socket is {'/tmp/porelo-build.sock'}
        And I go on
        And I say it is called {'the build machine'}
        And I leave adding it
        And I open the machine dialog
        And I go on with what was left
        And I add the machine
        Then the machine {'the build machine'} is watched through {'/tmp/porelo-build.sock'}

    # Harm: the page of a machine just added asks it before its socket answered, and stays with that error.
    Scenario: the connections of a new machine are asked once it answers, not before
        Given the new machine answers only after a moment
        When I add another machine called {'the build machine'}
        And I open the credentials of {'the build machine'}
        And the new machine answers
        Then the page {'Credentials'} of {'the build machine'} is open
        And it does not say {'has not answered yet'}
        And adding a connection is offered
