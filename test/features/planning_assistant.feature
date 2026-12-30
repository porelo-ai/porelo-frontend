# Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@linux
Feature: Start an assistant from the planning board

    Background:
        Given a backend with planning
        And the app is running
        When I open the planning board
        And the work rules offer the agents {'an-agent'} and {'other-agent'}

    # Harm: an assistant is ordered with an agent the person never chose, or its terminal is nowhere to be found.
    Scenario: The person says what to do and picks the agent, and opens the assistant's terminal once it is ready
        When I tell the assistant {'Put the three stories about the login together'}
        And I start the assistant with the agent {'other-agent'}
        Then the planner was asked for the assistant with the agent {'other-agent'}
        And the window asked its machine to start no ordered task
        And the session is not on screen
        When I open the assistant's terminal from the board
        Then the session of the assistant is on screen

    # Harm: an assistant the person turned away is started all the same, and may write to the board.
    Scenario: Turning the assistant away starts nothing
        When I tell the assistant {'Put the three stories about the login together'}
        And I turn the assistant away
        Then no assistant is started
        And no notice says a Start was refused

    # Harm: an assistant is started on a project whose file does not let it write, and nobody learns what is missing.
    Scenario: A project file that lacks lines shows them first, and nothing is started
        Given the project file lacks the line {'signed: true'}
        When I press Start assistant
        Then the wizard shows the line {'signed: true'} and asks nothing yet
        And no assistant is started

    # Harm: an assistant Porelo refused to start is shown as started, or its refusal is said nowhere the person reads.
    Scenario: An assistant Porelo refuses to start is said on the board in the planner's words and opens no session
        Given the planner's assistant start is refused as {'NoCertifiedKey'} saying {'Porelo has no certified key left for this start.'}
        When I tell the assistant {'Put the three stories about the login together'}
        And I start the assistant with the agent {'other-agent'}
        Then the planning board says once {'Porelo has no certified key left for this start.'}
        And the session is not on screen

    # Harm: an assistant held for a locked vault seems to do nothing, and the person never learns what lifts the hold.
    Scenario: An assistant held for a locked vault is said on the board with what lifts the hold, and opens no session
        Given the planner holds the assistant's start because {'the Porelo-Vault is locked'}
        When I tell the assistant {'Put the three stories about the login together'}
        And I start the assistant with the agent {'other-agent'}
        Then the planning board says once {'the Porelo-Vault is locked. Unlock it in Porelo.'}
        And the session is not on screen

    # Harm: an assistant held while Porelo holds the starts seems to do nothing, and the person orders it again.
    Scenario: An assistant held while Porelo holds the starts is said on the board, and opens no session
        Given the planner holds the assistant's start because {'Porelo holds the starts'}
        When I tell the assistant {'Put the three stories about the login together'}
        And I start the assistant with the agent {'other-agent'}
        Then the planning board says once {'Porelo holds the starts on this machine. Lift the hold in Porelo.'}
        And the session is not on screen

    # Harm: an assistant that waits for a function the machine lacks is an error on the board, or waits without a word.
    Scenario: An assistant that waits for a function this machine lacks is said on the board, and opens no session
        Given the planner holds the assistant's start because {'this machine offers no gate'}
        When I tell the assistant {'Put the three stories about the login together'}
        And I start the assistant with the agent {'other-agent'}
        Then the planning board says once {"this machine's Porelo does not offer Gate."}
        And the session is not on screen
