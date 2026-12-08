Feature: Discuss an idea with an agent from the planning board

    Background:
        Given a backend with planning
        And the app is running
        When I open the planning board

    # Harm: a discussion is ordered with an agent the person never chose, or as an ordinary task that may push.
    Scenario: The person picks the agent and the discussion reads every repository, read only
        When I offer the idea {'Let the board show who is at work'} for discussion
        Then the discussion's Start says {'every repository of the project, read only'}
        When I start the discussion with the agent {'other-agent'}
        Then the planner was asked to discuss the idea with the agent {'other-agent'}
        And the window asked its machine to start no ordered task

    # Harm: a discussion the person turned away is ordered all the same.
    Scenario: Turning the discussion's Start away starts nothing
        When I offer the idea {'Let the board show who is at work'} for discussion
        And I turn the discussion's Start away
        Then no discussion is started

    # Harm: a discussion the person turned away is logged and noticed as the machine's refusal.
    Scenario: A discussion Start turned away is neither logged as refused nor noticed
        Given the window's log is kept
        When I offer the idea {'Let the board show who is at work'} for discussion
        And I turn the discussion's Start away
        Then the window's log says nothing of {'was refused'}
        And no notice says a Start was refused
