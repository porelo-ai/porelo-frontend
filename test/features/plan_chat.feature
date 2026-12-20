Feature: a plan's chat opens from its work

    # Harm: work of a plan offers no way into its chat, or work of no plan offers one that leads nowhere.
    Scenario: work in a plan offers its plan's chat
        Given a backend with work on it
        And work {'porelo-checkout-planned'} in {'checkout'} has the conversation {'plan-1'}
        And the app is running
        When I open the menu of the tile {'porelo-checkout-planned'}
        Then the menu holds {"Open its plan's chat"}

    Scenario: work with a chat of its own offers none
        Given a backend with work on it
        And work {'porelo-checkout-alone'} in {'checkout'} has the conversation {'talk'}
        And the app is running
        When I open the menu of the tile {'porelo-checkout-alone'}
        Then the menu does not hold {"Open its plan's chat"}

    Scenario: work that stands alone offers none
        Given a backend with work on it
        And the app is running
        When I open the menu of the tile {'porelo-checkout-migrate'}
        Then the menu does not hold {"Open its plan's chat"}
