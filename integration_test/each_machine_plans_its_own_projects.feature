# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. Run by tool/walk_each_machine.sh on three test machines, never in the Build.
Feature: Each machine plans its own projects, walked through the window

    # The window runs on "laptop" and watches "laptop", "host" and a third machine without a planner. Every step
    # clicks and reads what a person clicks and reads; what the window cannot see (the host while the laptop is
    # stopped) is read by the driver's read-only probes and handed to the step that says it. The laptop's stop and
    # the host's reboot are the driver's, asked for by the step before them; nothing is set up between the steps.
    # Each author's work lands only when the person approves it at the gate, so the readers wait for the window.
    Scenario: each machine plans its own, through a stopped laptop and a restarted host
        Given the window runs on the laptop and watches the walk's machines
        Then each watched machine has Planning with Board and Open work, and none stands at the top
        When I open Planning of the laptop
        Then its head names the laptop and only the laptop's own project is offered
        When I open Planning of the host
        Then its head names the host and the host's and the shared project are offered with their needs-you counts
        When I release a plan of the host's project
        Then the release showed the plan's end and the window said how many keys of how many it certified
        When I press Start work and close the window while the laptop stops
        Then the host ran its authors to their end and no reader started without my approval
        When the laptop and the window start again
        Then the kept place of the host's project is open and its board shows the work done without the window
        When I approve each author's work at the gate
        Then the three readers start
        When the host restarts while an unattended task runs
        Then the host's page and Needs you say it restarted, the host is marked Restarted, and Start work starts nothing
        When I press Go on once and confirm
        Then the notice, its Needs-you row and the mark are gone, the interrupted task runs on and the held work starts
        When I open Planning of the machine without a planner
        Then it offers to set a planner up
