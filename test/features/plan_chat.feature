Feature: a chat opens from the work that talks in it

    # Harm: work in a chat offers no way into it, or work in none offers one that leads nowhere.
    Scenario: work in a plan offers its plan's chat
        Given a backend with work on it
        And work {'porelo-checkout-planned'} in {'checkout'} has the conversation {'plan-1'}
        And the app is running
        When I open the menu of the tile {'porelo-checkout-planned'}
        Then the menu holds {"Open its plan's chat"}

    Scenario: work in a chat of another name offers that chat
        Given a backend with work on it
        And work {'porelo-checkout-alone'} in {'checkout'} has the conversation {'talk'}
        And the app is running
        When I open the menu of the tile {'porelo-checkout-alone'}
        Then the menu holds {'Open chat'}
        And the menu does not hold {"Open its plan's chat"}

    Scenario: work that stands alone offers none
        Given a backend with work on it
        And the app is running
        When I open the menu of the tile {'porelo-checkout-migrate'}
        Then the menu does not hold {"Open its plan's chat"}
        And the menu does not hold {'Open chat'}
