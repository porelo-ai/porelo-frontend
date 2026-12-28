# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. Run by the workflow *Lima* alone, which is started by hand, on GitHub's Intel Mac,
# which is thrown away after it.
Feature: The window sets Porelo up in a Lima VM and works in it

    # One start of the window. The scenarios stand on the VM the first one makes: where it made none, each of the others
    # says so at once.
    Scenario: the window makes a VM and sets Porelo up in it, and every check passes
        Given the interface is running
        When I make a Lima VM with {'5'} GB of memory from the page of this computer
        And I set Porelo up in that VM with a passphrase made for this run
        Then every check of that VM passed and I watch it

    Scenario: the VM is this computer, and its page is read
        Given the interface is running
        And that VM was set up in time
        Then that VM is this computer under its name
        And the page of that VM is read

    # Left out by one line where the whole job comes near its limit: `--exclude-tags=lima-task` at the job's flutter test.
    @lima-task
    Scenario: what I type into the terminal of a task in the VM arrives
        Given the interface is running
        And that VM was set up in time
        And the vault in that VM is open
        And the test machine has Porelo's stub agent
        And work of the stub agent waits for input on the test machine
        When I work in that work by hand from the interface
        And I type {'Grüße von Zoë, mit Ångström und Leerzeichen'} into the terminal of the work
        Then the work received each line whole and unchanged
        And the work of the stub agent and its project are removed again

    Scenario: a daemon and a VM that are stopped are each said so, and answer again
        Given the interface is running
        And that VM was set up in time
        When I stop the daemon in that VM
        Then the page of that VM says {'Porelo does not run in it'}
        When I stop that VM
        Then the page of that VM says {'is stopped, and this window does not start it'}
        When I start that VM and the daemon in it again
        Then that VM answers again
