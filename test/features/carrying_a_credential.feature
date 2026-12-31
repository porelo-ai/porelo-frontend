# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Carrying a credential from this computer to a host

    Background:
        Given a backend with work on it
        And the app is running
        And a host {'elsewhere'} that carries credentials
        And I switch to the machine {'elsewhere'}
        And I show what this machine can authenticate against

    # Harm: the dialog says there is no key where the vault keeps one, a carry says it went while the host holds
    # nothing, or the host's page still reads the provider as not authenticated after it, so somebody carries again or
    # starts work that fails for want of it.
    Scenario: the API key the vault here keeps for a provider is carried, and the host reads its provider as authenticated
        Given the vault here holds {'other-provider'} of kind {'api-key'}
        Then it says {'other-provider · not authenticated'}
        When I open the provider {'Another Provider'}
        And I import {'other-provider'} from this computer
        And I pick {'vault other-provider-api-key'} to carry
        And I press {'Carry to elsewhere'}
        Then the carry says {'Carried: the host holds it as other-provider'}
        And the host holds {'other-provider'} of kind {'api-key'}
        When I press {'Close'}
        Then it says {'other-provider · authenticated'}

    # Harm: a person who also signed in with a subscription cannot take their key to a host.
    Scenario: the API key is carried also where the vault here keeps a subscription beside it
        Given the vault here holds {'other-provider'} of kind {'oauth'}
        And the vault here holds {'other-provider'} of kind {'api-key'}
        When I open the provider {'Another Provider'}
        And I import {'other-provider'} from this computer
        And I pick {'vault other-provider-api-key'} to carry
        And I press {'Carry to elsewhere'}
        Then the carry says {'Carried: the host holds it as other-provider'}
        And the host holds {'other-provider'} of kind {'api-key'}

    # Harm: an API key porelo lists an agent here holding is not offered, is sealed by a vault name rather than by agent
    # and provider, or carrying it leaves the host's provider unauthenticated.
    Scenario: the API key an agent here holds is carried, and the host reads its provider as authenticated
        Given the agent {'an-agent'} here is signed in to {'other-provider'} as {'api-key'}
        Then it says {'other-provider · not authenticated'}
        When I open the provider {'Another Provider'}
        And I import {'other-provider'} from this computer
        And I pick {'agent an-agent'} to carry
        And I press {'Carry to elsewhere'}
        Then the carry says {'Carried: the host holds it as other-provider'}
        And this computer sealed what {'an-agent'} holds for {'other-provider'}
        And the host holds {'other-provider'} of kind {'api-key'}
        When I press {'Close'}
        Then it says {'other-provider · authenticated'}

    # Harm: a subscription sign-in that ends by itself reaches a host, or the refusal is a bare word that says neither
    # why nor what to do instead.
    Scenario: a sign-in that is a subscription by the time it is carried stays here, and says to sign in on the host
        Given the agent {'an-agent'} here is signed in to {'other-provider'} as {'api-key'}
        When I open the provider {'Another Provider'}
        And I import {'other-provider'} from this computer
        And I pick {'agent an-agent'} to carry
        And the agent {'an-agent'} here now holds only {'oauth'} for {'other-provider'}
        And I press {'Carry to elsewhere'}
        Then the carry says {'a copy could not be renewed. Sign in on the host instead.'}
        And it does not say {'SIGN_IN_INSTEAD'}
        When I press {'Cancel'}
        Then it says {'other-provider · not authenticated'}

    # Harm: a carry overwrites what the host already holds without being asked, or the replace asked for reuses the
    # spent one-use key and never lands.
    Scenario: what the host already holds is kept until replacing it is asked for
        Given the host already holds {'other-provider'} of kind {'api-key'}
        And the vault here holds {'other-provider'} of kind {'api-key'}
        When I open the provider {'Another Provider'}
        And I import {'other-provider'} from this computer
        And I pick {'vault other-provider-api-key'} to carry
        And I press {'Carry to elsewhere'}
        Then the carry says {'The host already holds other-provider and kept it'}
        And the host's API key for {'other-provider'} is {'its own'}
        When I press {'Replace it on the host'}
        Then the carry says {'Carried: the host holds it as other-provider'}
        And the host's API key for {'other-provider'} is {'the one carried'}
