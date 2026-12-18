# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Work on several repositories, each with its own push and build

    Background:
        Given a backend with work on it
        And the app is running
        And I go to the work
        And I select the project {'checkout'}
        And the work {'porelo-checkout-migrate'} is on the repositories {'libs/core'}, {'apps/web'} and {'docs'}
        And I select the work {'porelo-checkout-migrate'}

    Scenario: before it is approved every repository waits for review
        When I open the selection
        Then the repository {'libs/core'} of the open work says {'Waits for review'}
        And the repository {'apps/web'} of the open work says {'Waits for review'}
        And the repository {'docs'} of the open work says {'Waits for review'}

    Scenario: approving says what each repository got, and each row keeps it
        Given the next approval leaves {'docs'} as {'unchanged'} saying {''}
        When I review what is waiting at the gate
        And I open the waiting push
        And I forward it onto the branch {'porelo/migrate'}
        Then the status line mentions {'libs/core: pushed to porelo/migrate'}
        And the status line mentions {'docs: the task changed nothing there'}
        When I open the selection
        Then the repository {'libs/core'} of the open work says {'Pushed to porelo/migrate, 5d1f0c3b7a9e'}
        And the repository {'docs'} of the open work says {'The task changed nothing there, so it has no branch'}

    Scenario: in an online project each repository shows its own build, and the tile the machine's word over all
        Given the project of {'porelo-checkout-migrate'} is {'online'}
        And the repository {'libs/core'} of {'porelo-checkout-migrate'} was pushed and its build failed in {'Build / unit tests'}
        And the repository {'apps/web'} of {'porelo-checkout-migrate'} was pushed and has no build yet
        And the work {'porelo-checkout-migrate'} counts as built as {'failure'}
        Then a tile says {'Build failed'}
        And a tile says {'3 repositories · failed in libs/core'}
        When I open the selection
        Then the repository {'libs/core'} of the open work says {'Branch porelo/migrate'}
        And the repository {'libs/core'} of the open work says {'Build / unit tests: failure, log in /porelo/files/build-core-1.log'}
        And the repository {'apps/web'} of the open work says {'no build read yet; read from forgejo'}
        And the repository {'docs'} of the open work says {'Nothing released yet'}

    Scenario: in a guarded project a repository shows its push and no build, whatever the machine sends
        Given the repository {'libs/core'} of {'porelo-checkout-migrate'} was pushed and its build failed in {'Build / unit tests'}
        And the work {'porelo-checkout-migrate'} counts as built as {'failure'}
        When I open the selection
        Then the repository {'libs/core'} of the open work says {'pushed to porelo/migrate'}
        And it does not say {'unit tests'}

    Scenario: a repository that refused keeps its reason, and approving again sends the same commit and branch
        Given the next approval leaves {'apps/web'} as {'refused'} saying {'no write access'}
        When I review what is waiting at the gate
        And I open the waiting push
        And I forward it onto the branch {'porelo/migrate'}
        Then it says {'Not every repository got this work'}
        And it says {'apps/web: refused, nothing went: no write access'}
        And no push went upstream
        When I approve it again
        Then it does not say {'Not every repository got this work'}
        And both approvals sent the commit {'9a3c1f2e4b5d6a7c8e9f0a1b2c3d4e5f6a7b8c9d'} onto {'porelo/migrate'}

    Scenario: a push that may not have arrived says so, and approving again answers where it did
        Given the next approval leaves {'apps/web'} as {'uncertain'} saying {'the connection ended'}
        When I review what is waiting at the gate
        And I open the waiting push
        And I forward it onto the branch {'porelo/migrate'}
        Then it says {'apps/web: may or may not have arrived: the connection ended'}
        When I approve it again
        Then the status line mentions {'apps/web: pushed to porelo/migrate'}

    Scenario: the refusal is still on the row once the review is left, with the way back to the review
        Given the next approval leaves {'apps/web'} as {'refused'} saying {'no write access'}
        When I review what is waiting at the gate
        And I open the waiting push
        And I forward it onto the branch {'porelo/migrate'}
        And I close what is open
        And I refresh every machine
        And I open the selection
        Then the repository {'apps/web'} of the open work says {'Last release: refused, nothing went: no write access'}
        When I open the review of the repository {'apps/web'} of the open work
        Then it says {'Not every repository got this work'}

    Scenario: a push another window decided is no longer offered to approve again
        Given the next approval leaves {'apps/web'} as {'refused'} saying {'no write access'}
        When I review what is waiting at the gate
        And I open the waiting push
        And I forward it onto the branch {'porelo/migrate'}
        And another window decides the waiting push
        And I approve it again
        Then it does not say {'Not every repository got this work'}

    Scenario: work in a checkout Porelo made is approved without a branch asked
        Given the checkout of {'porelo-checkout-migrate'} was made by Porelo
        When I review what is waiting at the gate
        And I open the waiting push
        And I forward it without naming a branch
        Then the status line mentions {'libs/core: pushed to porelo/migrate'}
        And the forward named no branch

    Scenario: files no repository gets are named before the work is approved, and again after
        Given the checkout of {'porelo-checkout-migrate'} was made by Porelo
        And the file {'README.md'} of the waiting push lies outside every repository
        When I review what is waiting at the gate
        And I open the waiting push
        Then it says {'No repository gets these files'}
        And it says {'README.md'}
        When I forward it without naming a branch
        Then the status line mentions {'No repository got README.md'}

    Scenario: a machine that names the repositories but not how they stand needs a newer Porelo
        Given the machine says nothing of the repositories of {'porelo-checkout-migrate'} but that its repository holds {3}
        When I open the selection
        Then it says {'It works on 3 repositories. It does not say what each repository got: its Porelo needs to be newer.'}
        And it does not say {'Nothing released yet'}
