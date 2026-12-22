# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Working with a machine that offers only the core

    Background:
        Given a backend that offers only the core
        And the app is running
        And I go to the work

    # Harm: the window asks for what the machine does not have, and says at every place that it is missing.
    Scenario: its work is listed and nothing beyond the core is asked
        Then the work {'porelo-checkout-shell'} is listed
        When I go to what needs a person
        Then nothing needs me
        And it does not say {'cannot list the messages'}
        And nothing beyond the core was asked

    # Harm: a person cannot start work there, or starts it and learns afterwards that nothing of it is kept.
    Scenario: a task is started in an empty folder, which is said before
        Given the project {'checkout'} has the repositories {'checkout, payments-api'}
        And I select the project {'checkout'}
        When I start work in this project
        Then the start has the steps {'Machine & project, The task, Check and start'}
        When I go on to the review
        Then the review answers {'Machine, Project, Name, Agent, How you are involved'}
        And it says {'The agent works in an empty folder. Nothing it makes is committed, and it is gone when the task is removed.'}
        When I start it
        Then the launch named the project {'checkout'}
        And the launch had no gate
        And nothing beyond the core was asked

    Scenario: a task is watched and stopped
        Given the work also has the log {'task.log'}
        And I select the project {'checkout'}
        And I select the work {'porelo-checkout-shell'}
        And I open the selection
        When I read the log {'task.log'}
        And the log prints {'building the image'}
        Then the log shows {'building the image'}
        When I go to the work
        And I stop the selected work
        Then the stop asked for {'porelo-checkout-shell'}
        And nothing beyond the core was asked

    Scenario: its page says it is connected and offers to start work
        When I open the details of {'this machine'}
        Then it says {'Ready to work'}
        And it does not say {'the vault is open'}
        And nothing beyond the core was asked
