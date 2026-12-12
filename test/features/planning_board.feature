# Linux only: planning is opened on this computer, and on Windows this computer is a WSL distribution there, which this fleet does not list.
@linux
Feature: The stories of a project on a planning board

    Background:
        Given a backend with planning
        And the app is running

    # Harm: planning work is invisible or placed in a state the machine did not report.
    Scenario: A story stands in the state the machine reports
        When I open the planning board
        Then the planning story {'ST291'} is in {'Backlog'}
        And the planning phases follow the workflow
        And the planning states put working states first

    # Harm: a renamed workflow loses stories or leaves them under an obsolete state.
    Scenario: A renamed state arrives with its stories
        When I open the planning board
        And the planning state is renamed on the machine
        Then the planning story {'ST294'} is in {'Investigating'}
        And the old planning state is absent

    # Harm: less important work obscures work that must be handled first.
    Scenario: Stories sort by priority and then their number
        When I open the planning board
        Then the planning build stories are sorted

    # Harm: folding hides the amount and urgency of waiting work.
    Scenario: A folded phase retains its count and priority marks
        When I open the planning board
        And I fold the planning phase {'Build'}
        Then the folded planning build retains its count and marks

    # Harm: closed work crowds current work or cannot be found again.
    Scenario: Closed states can be revealed
        When I open the planning board
        Then closed planning states start folded
        When I unfold closed planning states
        Then closed planning states are shown

    # Harm: another person changes the board while the window keeps an obsolete snapshot.
    Scenario: A changed watch answer replaces the board without reload
        When I open the planning board
        And the machine moves a planning story
        Then the planning story {'ST291'} is in {'Review'}
        And the moved planning story is absent from backlog

    # Harm: unsupported methods leave the page spinning or offer unusable controls.
    Scenario: An older machine does not offer planning
        Given the machine has no planning
        When I open the planning board
        Then the machine does not offer planning

    # Harm: a daemon refusal is hidden behind a board that still looks current.
    Scenario: A watch failure is shown in the machine words
        When I open the planning board
        And the planning watch fails
        Then the planning error says {'Planning store cannot be read'}

    # Harm: a daemon that answers WatchStories once, without more, loses the board it answered.
    Scenario: An ended single-answer watch keeps its board
        When I open the planning board
        And the planning watch ends
        Then the planning story {'ST291'} is in {'Backlog'}

    # Harm: filters conceal or retain work outside the chosen priority and search.
    Scenario: Priority and search narrow the board
        When I open the planning board
        And I filter planning to high and above
        Then low priority planning stories are hidden
        When I search planning for {'ST291'}
        Then only the searched planning story remains

    # Harm: a narrow window makes planning controls unreachable or crashes its layout.
    Scenario: Planning remains usable in a narrow window
        When I open the planning board
        And the window is {390} pixels wide
        Then the planning search is reachable

    # Harm: a failed preferred provider hides an available current board elsewhere.
    Scenario: A live provider supplies the board when the preferred watch fails
        Given another machine offers the same project planning
        When I open the planning board
        And the planning watch fails
        Then the other planning provider supplies the board

    # Harm: a planning failure leaves updates stopped until the whole machine reconnects.
    Scenario: Planning can be retried while the machine stays connected
        When I open the planning board
        And the planning watch fails
        And I reload planning
        And the machine moves a planning story
        Then the planning story {'ST291'} is in {'Review'}

    # Harm: inferred rounds hide how many readings the machine has actually run.
    Scenario: Reading rounds come from the machine for Reading and Reworking
        When I open the planning board
        And the machine reports issues in Reading and Reworking
        Then the planning story {'ST291'} shows reading {'2 of 5, 4 of 7'}

    # Harm: a stopped reading stays unnoticed and cannot be reached for a decision.
    Scenario: Stopped reading leads to Needs you
        When I open the planning board
        And the machine reports a stopped reading
        Then the planning reading of {'ST291'} needs attention
        When I press the planning reading of {'ST291'}
        Then the section shown is {'Needs you'}

    # Harm: a stopped story's row in Needs you cannot start its work again until the planning board was opened once.
    Scenario: A stopped story's row in Needs you offers to start again
        When the machine reports a stopped run of {'ST291'}
        And I go to what needs a person
        Then the Needs you row of {'B540'} offers to start again

    # Harm: a story's raised work keeps its agents running, as its row in Needs you cannot stop it until the planning
    # board was opened once.
    Scenario: A raised story's row in Needs you stops its work
        When the planner started task {'pi-2'} of {'ST291'} whose issue needs you for {'SAVE_REFUSED'}
        And I go to what needs a person
        Then the Needs you row of {'B540'} offers to stop its work
        When I stop the work of the Needs you row of {'B540'}
        Then task {'pi-2'} was stopped on this machine

    # Harm: a person cannot tell why a planning row needs them, as it shows the planner's code for programs.
    Scenario: A planning row whose findings were not saved says so in words, never its code
        When the machine reports a run of {'ST291'} whose issue needs you for {'SAVE_REFUSED'}
        And I go to what needs a person
        Then what needs you says {'SAVE_REFUSED'} in words only

    # Harm: a person cannot tell why a planning row needs them, as it shows the planner's code for programs.
    Scenario: A stopped planning row says so in words, never its code
        When the machine reports a stopped run of {'ST291'}
        And I go to what needs a person
        Then what needs you says {'STOPPED'} in words only

    # Harm: the planner loads and polls every listed project from the window's start, not only the one shown.
    Scenario: Only the project shown is followed
        Given the machine has the project {'payments'} from {'git@github.com:acme/payments.git'}
        And the machine has the project {'billing'} from {'git@github.com:acme/billing.git'}
        When I open the planning board
        Then the planner follows only the project {'checkout'}
        When I show the planning project {'payments'}
        Then the planner follows only the project {'payments'}

    # Harm: a person's Refresh of the window has the planner read every listed project anew from its tracker.
    Scenario: Refresh of the window reads only the project shown anew
        Given the machine has the project {'payments'} from {'git@github.com:acme/payments.git'}
        When I open the planning board
        And I refresh every machine
        Then the planner was asked to read only the project {'checkout'} anew

    # Harm: the window's Refresh by its key has the planner read every listed project anew from its tracker.
    Scenario: Shift and F5 read only the project shown anew
        Given the machine has the project {'payments'} from {'git@github.com:acme/payments.git'}
        When I open the planning board
        And I press Shift and F5
        Then the planner was asked to read only the project {'checkout'} anew
