# Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@linux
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

    # Harm: a discussion Porelo refused to start is shown as started, or its refusal is said nowhere the person reads.
    Scenario: A discussion Porelo refuses to start is said on the board in the planner's words and opens no session
        Given the planner's discussion Start is refused as {'NoCertifiedKey'} saying {'Porelo has no certified key left for this start.'}
        When I offer the idea {'Let the board show who is at work'} for discussion
        And I start the discussion with the agent {'other-agent'}
        Then the planning board says once {'Porelo has no certified key left for this start.'}
        And the session is not on screen

    # Harm: a discussion held for a locked vault seems to do nothing, and the person never learns what lifts the hold.
    Scenario: A discussion held for a locked vault is said on the board with what lifts the hold, and opens no session
        Given the planner holds the discussion's Start because {'the Porelo-Vault is locked'}
        When I offer the idea {'Let the board show who is at work'} for discussion
        And I start the discussion with the agent {'other-agent'}
        Then the planning board says once {'the Porelo-Vault is locked. Unlock it in Porelo.'}
        And the session is not on screen

    # Harm: a discussion held while Porelo holds the starts seems to do nothing, and the person orders it again.
    Scenario: A discussion held while Porelo holds the starts is said on the board, and opens no session
        Given the planner holds the discussion's Start because {'Porelo holds the starts'}
        When I offer the idea {'Let the board show who is at work'} for discussion
        And I start the discussion with the agent {'other-agent'}
        Then the planning board says once {'Porelo holds the starts on this machine. Lift the hold in Porelo.'}
        And the session is not on screen

    # Harm: a discussion that waits for a function the machine lacks is an error on the board, or waits without a word.
    Scenario: A discussion that waits for a function this machine lacks is said on the board, and opens no session
        Given the planner holds the discussion's Start because {'this machine offers no gate'}
        When I offer the idea {'Let the board show who is at work'} for discussion
        And I start the discussion with the agent {'other-agent'}
        Then the planning board says once {"this machine's Porelo does not offer Gate."}
        And the session is not on screen
