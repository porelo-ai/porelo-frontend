# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: A task's drafts, listed on its page and opened as the window's copy

    Background:
        Given a backend with work on it
        And drafts open in a viewer this test watches
        And the app is running
        And I go to the work
        And I select the project {'checkout'}
        And I select the work {'porelo-checkout-shell'}

    Scenario: the drafts a task showed are listed newest first, with their names as text
        Given the work {'porelo-checkout-shell'} showed a {'png'} named {'chart.png'}
        And the work {'porelo-checkout-shell'} showed a {'gif'} named {'loop.gif'}
        When I open the selection
        Then the drafts read {'2, 1'}
        And it says {'chart.png'}
        And it says {'loop.gif'}

    Scenario: a draft shown while the page is open joins the list at its top
        Given the work {'porelo-checkout-shell'} showed a {'png'} named {'first.png'}
        When I open the selection
        And the work {'porelo-checkout-shell'} showed a {'png'} named {'second.png'}
        Then the drafts read {'2, 1'}

    Scenario: a draft the machine pushed out leaves the list
        Given the work {'porelo-checkout-shell'} showed a {'png'} named {'old.png'}
        And the work {'porelo-checkout-shell'} showed a {'png'} named {'new.png'}
        When I open the selection
        And the draft {1} of the work {'porelo-checkout-shell'} is pushed out
        Then the drafts read {'2'}

    Scenario: a click opens the window's own copy, kept to this account, never under the task's name
        Given the work {'porelo-checkout-shell'} showed a {'png'} named {'chart.png'}
        When I open the selection
        And I click the draft {1}
        Then the viewer opened only {'porelo-checkout-shell-1.png'} kept to this account
        And the opened copy holds the bytes of draft {1} of the work {'porelo-checkout-shell'}
        And no copy is named after {'chart'}

    Scenario: a copy whose digest differs from what the machine named is not opened
        Given the work {'porelo-checkout-shell'} showed a {'png'} whose bytes differ from what the machine named
        When I open the selection
        And I click the draft {1}
        Then it says {'not what the machine named'}
        And the viewer opened nothing

    Scenario: a drawing opens as a PNG the window made, never as the drawing
        Given the work {'porelo-checkout-shell'} showed a {'svg'} named {'plan.svg'}
        When I open the selection
        And I click the draft {1}
        Then the viewer opened only {'porelo-checkout-shell-1.png'} kept to this account
        And the opened copy is a PNG
        And no copy is named after {'.svg'}

    Scenario: a machine that hands out no drafts shows no Drafts section
        Given the machine hands out no drafts
        When I open the selection
        Then there is no Drafts section
