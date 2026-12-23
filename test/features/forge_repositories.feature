# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: A forge's repositories, and what waits at a gate

    Background:
        Given a backend with work on it
        And the app is running

    # Harm: a person is asked for a token again although the machine holds one.
    Scenario: the repositories the machine's account reaches are listed without a token here
        Given the machine's accounts reach {'acme/api'} and {'acme/web'}
        When I open central forges
        And I choose the forge {'github.com'}
        Then it says {'GitHub'}
        And no token is asked for
        And the forge's repository {'acme/api'} is listed

    # Push access lets the person commit the machine-signers change; administration is unnecessary.
    Scenario: every repository says whether it can be pushed to
        Given the machine's accounts reach {'acme/api'} and {'acme/web'}
        When I open central forges
        And I choose the forge {'github.com'}
        Then the forge's repository {'acme/api'} says {'can push'}
        And the forge's repository {'acme/web'} says {'can push'}

    Scenario: the list narrows to what is searched for
        Given the machine's accounts reach {'acme/api'} and {'acme/web'}
        When I open central forges
        And I choose the forge {'github.com'}
        And I search the repositories for {'web'}
        Then the forge's repository {'acme/web'} is listed
        And the forge's repository {'acme/api'} is not listed

    # Walk 8: "When I am done, I must be able to clear everything on the server very
    # simply." One action, one confirmation, and what was removed and what was left said.
    Scenario: a machine is cleared in one step
        Given the machine has the project {'api'} from {'git@github.com:acme/api.git'}
        When I choose the command {'Clear this machine of everything Porelo put there…'}
        Then it says {'This goes, on'}
        When I press {'Clear it'}
        Then the machine was cleared {'everything'}, after a dry run

    Scenario: a configuration change waiting at a machine's gate is reviewed, merged signed here, and cleared there
        Given the machine's accounts reach {'acme/api'} and {'acme/web'}
        And the machine has the project {'api'} from {'git@github.com:acme/api.git'}
        And the machine's gate holds the change {'plan'} saying {'Add the internal mirror'}
        When I open central forges
        And I choose the forge {'github.com'}
        And I look at the changes waiting at {'acme/api'}
        Then merging the change {'plan'} is not offered yet
        When I review the change {'plan'}
        Then it says {'+  sets: [internal-mirror]'}
        When I merge the change {'plan'} signed
        Then the change {'plan'} was merged here signed with {'SHA256:person'}
        And the machine was told {'plan'} landed on {'main'}
        And it says {'and pushed it to main.'}
        And the change {'plan'} is no longer listed

    Scenario: a landed merge whose push end the machine could not keep says so beside the merge, which stays done
        Given the machine's accounts reach {'acme/api'} and {'acme/web'}
        And the machine has the project {'api'} from {'git@github.com:acme/api.git'}
        And the machine's gate holds the change {'plan'} saying {'Add the internal mirror'}
        And the machine answers that the end of a push was not kept, saying {'the task record of plan is gone'}
        When I open central forges
        And I choose the forge {'github.com'}
        And I look at the changes waiting at {'acme/api'}
        And I review the change {'plan'}
        And I merge the change {'plan'} signed
        Then the machine was told {'plan'} landed on {'main'}
        And it says {'gate. The push'}
        And it says {'could not be kept: the task record of plan is gone'}
        And the change {'plan'} is no longer listed

    Scenario: a merge the upstream does not hold yet is said in the machine's words, and stays listed
        Given the machine's accounts reach {'acme/api'} and {'acme/web'}
        And the machine's gate holds the change {'plan'} saying {'Add the internal mirror'}
        And the upstream does not hold what is merged yet
        And the machine has the project {'api'} from {'git@github.com:acme/api.git'}
        When I open central forges
        And I choose the forge {'github.com'}
        And I look at the changes waiting at {'acme/api'}
        And I review the change {'plan'}
        And I merge the change {'plan'} signed
        Then it says {'push the merge first'}
        And the change {'plan'} is still listed

    # Walk 10: the forges are a place of their own, after Machines, laid out as Projects is.
    Scenario: the forges are a place of their own, after the machines, each opened to its repositories
        Given the machine's accounts reach {'acme/api'} and {'acme/web'}
        And the machine has the project {'checkout'} from {'git@github.com:acme/api.git'}
        Then the rail lists {'Machines, Forges, Projects'} in this order
        When I go to the forges
        Then it says {'Connect a forge'}
        When I choose the forge {'github.com'}
        Then the forge's repository {'acme/api'} is listed
        And the repository {'acme/api'} is worked on on {'this machine'}

    # Walk 10: Default left Projects; a repository is put into it from its card.
    Scenario: a repository is worked on in the Default project from its card
        Given the machine's accounts reach {'acme/api'} and {'acme/web'}
        When I go to the forges
        And I choose the forge {'github.com'}
        And I look at the forge's repository {'acme/api'}
        And I choose {'default-add'} from the card of {'acme/api'}
        Then default holds {'api'} at {'https://github.com/acme/api.git'}
