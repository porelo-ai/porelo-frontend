# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Starting work on several repositories in a new checkout

    Background:
        Given a backend with work on it
        And the machine has the project default
        And my forges on the machine serve {'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop'}
        And the app is running
        And I go to the work
        And I select the project {'checkout'}

    Scenario: repositories of my forges are chosen from a searched list and start in a new checkout in Default
        Given {'fuinorg/objects4j'} has the branches {'main, develop, maintenance/2.x'}
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        Then my forges list {'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop'}
        And it says {'4 repositories'}
        When I look for {'4J'} in my forges
        Then my forges list {'fuinorg/utils4j, fuinorg/objects4j'}
        And it says {'2 of 4 repositories'}
        When I put {'fuinorg/utils4j'} into the new checkout
        And I put {'fuinorg/objects4j'} into the new checkout
        Then the new checkout is called {'utils4j-objects4j'}
        When I look for {'maint'} in the branches of {'fuinorg/objects4j'}
        Then it says {'1 of 3 branches'}
        When I take the branch {'maintenance/2.x'}
        And I go on to the review
        Then it says {'https://github.com/fuinorg/objects4j.git, maintenance/2.x, in objects4j/'}
        And it says {'https://github.com/fuinorg/utils4j.git, the default branch (main), in utils4j/'}
        When I start it
        Then the launch was in {'default'} with the checkout {'utils4j-objects4j'} of {'fuinorg/utils4j, fuinorg/objects4j@maintenance/2.x'}

    # Harm: a repository looked for is taken as not existing, while the forge that holds it only did not answer.
    Scenario: a forge that does not answer is named above the list of the others
        Given the forge {'bitbucket.org'} does not list its repositories because {'no-credential'}
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        Then it says {'bitbucket.org is not in this list: the machine holds no credential for it'}
        And my forges list {'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop'}

    Scenario: a long list says how much of it is read, and reads on
        Given my forges answer {'2'} repositories at a time
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        Then it says {'2 of 4 repositories, the rest not read yet'}
        When I press {'Show more'}
        Then my forges list {'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop'}
        And it does not say {'the rest not read yet'}

    Scenario: a list that cannot be read is said, and read again
        Given my forges cannot be asked because {'the vault is locked'}
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        Then it says {'The list could not be read: the vault is locked'}
        And it does not say {'serve no repository'}
        When my forges can be asked again
        And I press {'Try again'}
        Then my forges list {'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop'}

    Scenario: the project's own repositories start together in a new checkout in the project
        Given the project {'checkout'} has the repositories {'checkout, payments-api, billing'}
        When I start work in this project
        And I let the repositories come from {'The project’s'}
        And I put the project repository {'payments-api'} into the new checkout
        And I put the project repository {'billing'} into the new checkout
        And I start it
        Then the launch was in {'checkout'} with the checkout {'payments-api-billing'} of {'payments-api, billing'}

    Scenario: a project with one repository does not offer to put its own together
        When I start work in this project
        And I go back to the repositories
        Then it says {'From my forges'}
        And it does not say {'The project’s'}

    # Harm: the work is done and then cannot be handed back.
    Scenario: a repository that cannot take the work holds the start and says so on its row
        Given the machine finds the repository {'utils4j'} as {'PUSH_REFUSED'}
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        And I put {'fuinorg/utils4j'} into the new checkout
        Then it says {'Your credential may not push there'}
        And I cannot go on

    Scenario: a repository whose push nobody could check is warned about and starts
        Given nobody can check the push to the repository {'utils4j'}
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        And I put {'fuinorg/utils4j'} into the new checkout
        Then it says {'Nobody could check whether it takes the branch of this work'}
        When I go on to the review
        Then it says {'Nobody could check whether it takes the branch of this work'}
        When I start it
        Then the launch was in {'default'} with the checkout {'utils4j'} of {'fuinorg/utils4j'}

    Scenario: a name the machine would refuse is refused before it is asked
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        And I put {'fuinorg/utils4j'} into the new checkout
        And I call the new checkout {'My Checkout'}
        Then it says {'holds only lowercase letters, digits'}
        And I cannot go on

    # Harm: an older machine starts work without the repositories that were chosen.
    Scenario: a machine that cannot start several repositories says so and is asked for none
        Given the machine cannot start several repositories
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        Then it says {'This machine needs a newer Porelo.'}
        And I cannot go on

    Scenario: several repositories of my forges are reached from the Default project's own start
        When I select the project {'default'}
        And I start work in this project
        And I press {'Several from my forges'}
        Then my forges list {'fuinorg/utils4j, fuinorg/objects4j, fuinorg/ddd-4-java, acme/shop'}
        When I put {'acme/shop'} into the new checkout
        And I start it
        Then the launch was in {'default'} with the checkout {'shop'} of {'acme/shop'}

    # Harm: everything chosen is lost where the machine finds a submodule only after fetching.
    Scenario: a repository refused after the dialog closed opens the same choices again with the refusal on its row
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        And I put {'fuinorg/utils4j'} into the new checkout
        And I put {'acme/shop'} into the new checkout
        And I start it
        And the start is refused as the repository {'shop'} holds a submodule
        Then the new checkout is called {'utils4j-shop'}
        And it says {'submodule'}
        And it says {'A repository could not take part when the work was started'}
        And I cannot go on
        When I press {'Try it again as it is'}
        Then it does not say {'A repository could not take part when the work was started'}

    Scenario: a start refused that was left can be changed from its own page
        When I start work in this project
        And I go back to the repositories
        And I let the repositories come from {'From my forges'}
        And I put {'acme/shop'} into the new checkout
        And I start it
        And the start is refused as the repository {'shop'} holds a submodule
        And I leave without starting
        And I press {'Change the repositories'}
        Then the new checkout is called {'shop'}
        And I cannot go on

    Scenario: a job on several repositories makes its checkout anew where the machine has it no longer
        Given the job {'nightly'} is already named on the checkout {'utils4j-shop'} of {'fuinorg/utils4j, acme/shop@next'}
        When I select the project {'default'}
        And I choose the command {'Run nightly in default'}
        Then it says {'The checkout utils4j-shop is not on this machine.'}
        And the new checkout is called {'utils4j-shop'}
        When I start it
        Then the launch was in {'default'} with the checkout {'utils4j-shop'} of {'fuinorg/utils4j, acme/shop@next'}
