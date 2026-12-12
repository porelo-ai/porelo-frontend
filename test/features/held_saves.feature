# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Saves the planner holds wait in Needs you until resent or dropped

    Background:
        Given a backend with planning
        And the app is running
        And I go to what needs a person

    # Harm: a save the planner could not write waits unseen, or stays counted once it was written.
    Scenario: A save made on the board is held with Resend and Drop, and Resend clears it
        When the planner holds a save of {'cart-move'} made on the board
        Then Needs you holds the held saves of {'checkout'}
        And the held save of {'cart-move'} offers {'Resend and Drop'}
        # The work on the machine already waits on one question; the held saves are the second row.
        And Needs you counts {2}
        When I resend the held save of {'cart-move'}
        Then Needs you holds no held saves of {'checkout'}
        And Needs you counts {1}
        And the planner was asked to {'resend'} the held save of {'cart-move'}

    # Harm: a person decides on a held save without seeing what it changes, what the forge answered or how often it was
    # tried, or cannot hand the forge's request id on whole.
    Scenario: A held save opens to its change, the forge's answer and its tries, and its request id copies whole
        When the planner holds a save of {'cart-move'} made on the board
        And I open the held save of {'cart-move'}
        Then the held save of {'cart-move'} shows its change, the forges answer and its tries
        When I copy the request id of the held save of {'cart-move'}
        Then the clipboard holds the request id alone

    # Harm: the issue a held save changes is named in its card but cannot be opened, so the person looks it up by hand.
    Scenario: The issue of a held save opens its page in the browser
        Given the board of {'checkout'} gives {'cart-move'} the page {'https://example.org/stories/cart-move'}
        When the planner holds a save of {'cart-move'} made on the board
        And I open the issue of the held save of {'cart-move'}
        Then the browser was given {'https://example.org/stories/cart-move'}

    # Harm: a halted run's save is offered again from here, where only its run's Stop or Start decides it.
    Scenario: A halted run's held save can only be dropped
        When the planner holds a save of {'cart-move'} made by a halted run
        Then Needs you holds the held saves of {'checkout'}
        And the held save of {'cart-move'} offers {'Drop only'}

    # Harm: a save the person gave up stays in Needs you, or is written after all.
    Scenario: Drop removes a held save and writes nothing
        When the planner holds a save of {'cart-move'} made by a halted run
        And I drop the held save of {'cart-move'}
        Then Needs you holds no held saves of {'checkout'}
        And the planner was asked to {'drop'} the held save of {'cart-move'}

    # Harm: a resend the planner refused reads as written, or its reason is lost. The words are the planning screen's
    # own for SaveNotHeld, the same whatever text the planner sent with it.
    Scenario: A refused resend says the planner's reason and keeps the save
        Given the planner refuses to resend a save as no longer held
        When the planner holds a save of {'cart-move'} made on the board
        And I resend the held save of {'cart-move'}
        Then the held saves of {'checkout'} say {'The save is not held: it runs, or was sent again.'}
        And Needs you holds the held saves of {'checkout'}

    # Harm: resending a save the issue has moved past sets the issue back, and Resend all does it without a word.
    Scenario: A held save that would move an item back says so and offers Drop first
        When the planner holds a save of {'cart-move'} that would move it back
        And the planner holds a save of {'cart-label'} made on the board
        Then the held save of {'cart-move'} says it would move {'cart-move'} back
        And the held save of {'cart-move'} offers {'Drop first and Resend anyway'}
        And the held save of {'cart-label'} offers {'Resend and Drop'}
        And Resend all of {'checkout'} counts {1}

    # Harm: a save the tracker already holds stays in Needs you and counted until the person drops what is written.
    Scenario: A held save the tracker has passed leaves Needs you by itself
        When the planner holds a save of {'cart-move'} made on the board
        Then Needs you holds the held saves of {'checkout'}
        And Needs you counts {2}
        When the planner finds the held save of {'cart-move'} settled by the tracker
        Then Needs you holds no held saves of {'checkout'}
        And Needs you counts {1}

    # Harm: a held new issue whose write the tracker did not confirm reads as changing nothing, and the person sends it
    # again without knowing it may already stand.
    Scenario: A held create names what it creates and that its outcome is not known
        When the planner holds a create of the issue {'Round the cart total'} in {'payments-api'}
        Then Needs you holds the held saves of {'checkout'}
        And the held save of {'Round the cart total'} offers {'Resend and Drop'}
        When I open the held save of {'Round the cart total'}
        Then the held create of {'Round the cart total'} names the issue it creates in {'payments-api'} and that its outcome is not known

    # Harm: Resend of a create that may already stand makes a second issue without a word, or Cancel sends it anyway.
    Scenario: Resend of a held create asks first, and Cancel sends nothing
        When the planner holds a create of the issue {'Round the cart total'} in {'payments-api'}
        And I resend the held save of {'Round the cart total'}
        Then the resend question warns that a second item may be made
        When I cancel the resend question of {'Round the cart total'}
        Then Needs you holds the held saves of {'checkout'}
        And the planner was asked nothing about the held saves
        When I resend the held save of {'Round the cart total'}
        And I send the held save of {'Round the cart total'} again
        Then the planner was asked to {'resend'} the held save of {'Round the cart total'}

    # Harm: the person sends a create again while the board already holds the issue it made, and it stands twice.
    Scenario: The resend question of a held create names the item already standing under its title
        When the planner holds a create of the issue {'Round the cart total'} in {'payments-api'} standing as {'payments-api#12'}
        And I resend the held save of {'Round the cart total'}
        Then the resend question names {'payments-api#12'} standing under the title {'Round the cart total'}

    # Harm: a create that may stand cannot be given up, or is written after all when it is dropped.
    Scenario: A held create can be dropped, and nothing is written
        When the planner holds a create of the issue {'Round the cart total'} in {'payments-api'}
        And I drop the held save of {'Round the cart total'}
        Then Needs you holds no held saves of {'checkout'}
        And the planner was asked to {'drop'} the held save of {'Round the cart total'}

    # Harm: a new story's issues are not named, so the person cannot tell on the board whether they were made.
    Scenario: A held new story names the issues it creates with it
        When the planner holds a create of the story {'A faster board'} with the issues {'Read in parallel; Cache the pages'} in {'checkout'}
        And I open the held save of {'A faster board'}
        Then the held create of {'A faster board'} names the story it creates in {'checkout'} with the issues {'Read in parallel; Cache the pages'}

    # Harm: Resend all sends a create that may already stand along with the others, and the item stands twice.
    Scenario: Resend all leaves out a held create that may already stand
        When the planner holds a create of the issue {'Round the cart total'} in {'payments-api'}
        And the planner holds a save of {'cart-label'} made on the board
        Then Resend all of {'checkout'} counts {1}
