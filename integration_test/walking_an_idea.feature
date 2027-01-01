# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. Run by tool/walk_idea.sh against a local VM, never in the Build.
Feature: A real idea walks to Finished through the window

    # The window runs in a VM against that VM's own porelo and the planner the driver started
    # there for the run, as the test person. Each read step asks the planner's probe and porelo on the machine,
    # never the window, and the walk stops at the first step whose effect does not appear.
    # The steps from the accepted story on also run by themselves: PORELO_WALK_FROM=4 finds the story by its title.
    Scenario: an idea talked over with the assistant is taken to Finished
        Given the interface is running
        When I open the planning of the walk project
        Then the planner of the run answers for the project
        When I have the assistant of the board make a story without issues
        Then the planner holds the story without issues in Idea
        When I drop the story on Accept and start its assistant in the dialog
        Then the story stands in Pre-Analysis and its card leads into the terminal
        When I agree to the first issues of the story in that terminal
        Then the story stands in Accepted with its issues
        When I move each accepted issue of the story to Backlog one state at a time
        Then each issue stands in Backlog on the board
        When I ask for the work of the story to Implementing with the walk agent
        Then the proposal moved nothing
        When I order the work and start its builder task
        Then the builder task runs and the story stands in Implementing
        When the builder agent works until its task ends
        Then the forge holds the work of the builder agent
        When the window posts the end of the builder task
        Then each issue is in Reading for a reader
        When the window starts the offered reader task and it ends
        Then the story stands in Review
        When I set the story Finished
        Then the story stands in Finished and porelo holds its records
