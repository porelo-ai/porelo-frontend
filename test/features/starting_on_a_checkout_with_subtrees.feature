# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Starting work on a checkout that holds subtrees

    Background:
        Given a backend with work on it
        And the app is running
        And the project {'checkout'} has the repositories {'shop'}
        And I go to the work
        And I select the project {'checkout'}

    Scenario: the subtrees of a checkout show where they come from and start with it
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'https://me:secret@example.org/lib.git'} found by {'kept'}
        And the checkout of {'shop'} holds the subtree {'tools'} from {'https://example.org/tools.git'} found by {'made'}
        When I start work in this project
        And I go back to the repositories
        Then the row of the subtree {'vendor/lib'} says {'https://example.org/lib.git'}
        And the row of the subtree {'vendor/lib'} says {'main'}
        And the row of the subtree {'vendor/lib'} says {'squashed'}
        And the row of the subtree {'tools'} says {'https://example.org/tools.git'}
        And it does not say {'secret'}
        When I start it
        Then the launch was in the repository {'shop'} alone

    Scenario: a checkout without a subtree starts as before
        Given the checkout of {'shop'} holds the submodule {'docs/theme'}
        When I start work in this project
        And I go back to the repositories
        Then it does not say {'docs/theme'}
        And it does not say {'ubtree'}
        When I start it
        Then the launch was in the repository {'shop'} alone

    # Harm: the whole history of another repository reaches the agent, or work is done that cannot be handed back.
    Scenario: a subtree added without squash holds the start on its row
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} added without squash
        When I start work in this project
        And I go back to the repositories
        Then the row of the subtree {'vendor/lib'} says {'added without --squash'}
        And I cannot go on

    Scenario: a submodule beside a subtree holds the start on a row of its own
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'https://example.org/lib.git'} found by {'kept'}
        And the checkout of {'shop'} holds the submodule {'docs/theme'}
        When I start work in this project
        And I go back to the repositories
        Then the row of the subtree {'docs/theme'} says {'submodule'}
        And I cannot go on

    Scenario: an outcome this window does not know holds the start
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'https://example.org/lib.git'} found by {'kept'}
        And the machine finds the repository {'vendor/lib'} as {'SOMETHING_NEW'}
        When I start work in this project
        And I go back to the repositories
        Then the row of the subtree {'vendor/lib'} says {'said of vendor/lib'}
        And I cannot go on

    # Harm: work is pushed to an address that only a commit's text or a remote named.
    Scenario: a suggested address is used only once it is kept
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'git@example.org:lib.git'} found by {'remote'}
        When I start work in this project
        And I go back to the repositories
        Then the row of the subtree {'vendor/lib'} says {'only suggested'}
        And I cannot go on
        And the machine was asked to keep nothing
        When I keep the address of the subtree {'vendor/lib'}
        Then the machine was asked to keep {'shop vendor/lib git@example.org:lib.git main'}
        And the row of the subtree {'vendor/lib'} says {'kept on this machine'}
        And I can go on
        When I forget the address of the subtree {'vendor/lib'}
        Then I cannot go on
        And the row of the subtree {'vendor/lib'} says {'Where it comes from is not known'}

    Scenario: an unknown address is typed once and kept
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} of no known address
        When I start work in this project
        And I go back to the repositories
        Then I cannot go on
        When I type {'https://example.org/lib.git'} as the address of the subtree {'vendor/lib'}
        And I keep the address of the subtree {'vendor/lib'}
        Then the machine was asked to keep {'shop vendor/lib https://example.org/lib.git'}
        And I can go on

    # Harm: a password is sent on and written into the machine's record.
    Scenario: an address with a password is refused before anything is sent
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} of no known address
        When I start work in this project
        And I go back to the repositories
        And I type {'https://me:secret@example.org/lib.git'} as the address of the subtree {'vendor/lib'}
        And I keep the address of the subtree {'vendor/lib'}
        Then the machine was asked to keep nothing
        And the row of the subtree {'vendor/lib'} says {'without a name or a password'}
        And I cannot go on

    Scenario: an address that does not hold the directory is said and stays to be corrected
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} of no known address
        And the address does not hold the subtree
        When I start work in this project
        And I go back to the repositories
        And I type {'https://example.org/other.git'} as the address of the subtree {'vendor/lib'}
        And I keep the address of the subtree {'vendor/lib'}
        Then the row of the subtree {'vendor/lib'} says {'the address does not hold the commit'}
        And the address of the subtree {'vendor/lib'} still reads {'https://example.org/other.git'}
        And I cannot go on

    Scenario: a moved source is brought current on its row
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'https://example.org/lib.git'} found by {'kept'}
        And the checkout of {'shop'} holds the subtree {'tools'} from {'https://example.org/tools.git'} found by {'kept'}
        And the source of {'vendor/lib'} in the checkout of {'shop'} moved on
        And the machine holds the pull back
        When I start work in this project
        And I go back to the repositories
        Then the subtree {'tools'} cannot be brought current
        When I bring the subtree {'vendor/lib'} current
        Then the row of the subtree {'vendor/lib'} says {'Bringing it up'}
        And I cannot go on
        When the pull goes on
        Then the row of the subtree {'vendor/lib'} says {'pulled into the checkout'}
        And the subtree {'vendor/lib'} cannot be brought current
        And I can go on

    Scenario: a checkout with open work is not pulled into and its files are named
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'https://example.org/lib.git'} found by {'kept'}
        And the source of {'vendor/lib'} in the checkout of {'shop'} moved on
        And the checkout holds work that is not committed in {'notes.txt, src/open.dart'}
        When I start work in this project
        And I go back to the repositories
        And I bring the subtree {'vendor/lib'} current
        Then the row of the subtree {'vendor/lib'} says {'notes.txt'}
        And the row of the subtree {'vendor/lib'} says {'src/open.dart'}

    # Harm: work starts on an old copy that was shown as the newest.
    Scenario: a source nobody could ask is never shown as current
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'https://example.org/lib.git'} found by {'kept'}
        And nobody can say whether the source of {'vendor/lib'} in the checkout of {'shop'} moved because {'the host did not answer'}
        When I start work in this project
        And I go back to the repositories
        Then the row of the subtree {'vendor/lib'} says {'could not be checked: the host did not answer'}
        And the row of the subtree {'vendor/lib'} does not say {'newest'}
        And the subtree {'vendor/lib'} cannot be brought current

    Scenario: subtrees that cannot be read are said and read again
        Given the checkout of {'shop'} holds the subtree {'vendor/lib'} from {'https://example.org/lib.git'} found by {'kept'}
        And the subtrees of the checkout cannot be read because {'git is missing'}
        When I start work in this project
        And I go back to the repositories
        Then it says {'could not be read: git is missing'}
        When the subtrees of the checkout can be read again
        And I press {'Try again'}
        Then the row of the subtree {'vendor/lib'} says {'https://example.org/lib.git'}
