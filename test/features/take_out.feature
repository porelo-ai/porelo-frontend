# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Downloading a file out of a task, after a reminder of the risk

    Background:
        Given a backend with work on it
        And the tasks hold the file {'/workspace/report.pdf'} of {5000000} bytes
        And the tasks hold the file {'/workspace/notes.md'} of {300} bytes
        And the app is running
        And I go to the work

    Scenario: nothing of a file is asked for before the reminder is answered
        When I choose {'Download a file out of it'} from the menu of the tile {'porelo-checkout-shell'}
        Then it says {'Nobody reviewed the file.'}
        When I choose the file {'/workspace/report.pdf'} of the task
        And I press enter
        Then no part of a file was asked for
        When I press {'Cancel'}
        Then no part of a file was asked for

    Scenario: a file is saved whole, and the next one is reminded of again
        Given the file downloaded is saved as {'saved.pdf'}
        When I choose {'Download a file out of it'} from the menu of the tile {'porelo-checkout-shell'}
        And I choose the file {'/workspace/report.pdf'} of the task
        And I press {'Download it all the same…'}
        And the download ends
        Then the status line mentions {'Saved report.pdf as '}
        And the file {'saved.pdf'} saved is {'/workspace/report.pdf'} of {'porelo-checkout-shell'}
        When I choose {'Download a file out of it'} from the menu of the tile {'porelo-checkout-shell'}
        Then it says {'Nobody reviewed the file.'}
        And it says {'No file chosen'}

    Scenario: a refusal stands in the dialog, and another file can be chosen at once
        Given the tasks no longer hold the file {'/workspace/report.pdf'} they list
        And the file downloaded is saved as {'saved.md'}
        When I choose {'Download a file out of it'} from the menu of the tile {'porelo-checkout-shell'}
        And I choose the file {'/workspace/report.pdf'} of the task
        And I press {'Download it all the same…'}
        Then it says {'It is not there any more.'}
        When I choose the file {'/workspace/notes.md'} of the task
        Then it does not say {'It is not there any more.'}
        When I press {'Download it all the same…'}
        And the download ends
        Then the file {'saved.md'} saved is {'/workspace/notes.md'} of {'porelo-checkout-shell'}

    Scenario: a file that stands there stays unless the person has it replaced
        Given the file downloaded is saved as {'saved.md'}
        And a file {'saved.md'} holding {'older'} stands there
        When I choose {'Download a file out of it'} from the menu of the tile {'porelo-checkout-shell'}
        And I choose the file {'/workspace/notes.md'} of the task
        And I press {'Download it all the same…'}
        Then it says {'Replace it?'}
        When I press {'Cancel'}
        Then the file {'saved.md'} saved still holds {'older'}
        When I choose {'Download a file out of it'} from the menu of the tile {'porelo-checkout-shell'}
        And I choose the file {'/workspace/notes.md'} of the task
        And I press {'Download it all the same…'}
        And I press {'Replace it'}
        And the download ends
        Then the file {'saved.md'} saved is {'/workspace/notes.md'} of {'porelo-checkout-shell'}

    Scenario: a stopped task gives a file out and takes none
        Given the file downloaded is saved as {'saved.md'}
        When I open the menu of the tile {'porelo-checkout-migrate'}
        Then the menu offers {'Hand it a file from this computer'} as unavailable because {'not running'}
        When I close the menu
        And I choose {'Download a file out of it'} from the menu of the tile {'porelo-checkout-migrate'}
        And I choose the file {'/workspace/notes.md'} of the task
        And I press {'Download it all the same…'}
        And the download ends
        Then the file {'saved.md'} saved is {'/workspace/notes.md'} of {'porelo-checkout-migrate'}

    Scenario: a machine without the download offers it in neither place
        Given this machine gives no file out of a task
        When I open the menu of the tile {'porelo-checkout-shell'}
        Then the menu offers {'Hand it a file from this computer'}
        And the menu does not offer {'Download a file out of it'}
        When I close the menu
        And I choose {'See its details'} from the menu of the tile {'porelo-checkout-shell'}
        Then it says {'Hand it a file from this computer'}
        And it does not say {'Download a file out of it'}
