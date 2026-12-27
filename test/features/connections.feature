# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: How a machine connects out, and giving it a credential

    Background:
        Given a backend with work on it
        And the app is running
        And I go to the work

    # The list holds no secret, so it is read with the vault shut — which is what tells "configured,
    # open the vault" from "nothing here".
    Scenario: connections are listed with the vault shut, one outside it marked not protected
        Given the store is shut
        And the machine holds {'key-github'} for {'ssh://github.com'} as a key in the vault
        And the machine holds {'token-gitlab'} for {'https://gitlab.example/acme/'} as a token in a file
        When I choose the command {'Connections — how this machine connects out'}
        And I open the credential {'key-github'}
        Then it says {'ssh://github.com'}
        And it says {'while it is locked, nothing says whether the secret is there'}
        And the credential {'token-gitlab'} is marked not protected
        And the credential {'key-github'} is not marked not protected

    Scenario: the command finder opens the connections of the machine
        When I choose the command {'Connections — how this machine connects out'}
        Then the connections of the machine are open

    # https may be a token or a login and password, so the address cannot decide it. Only the kinds the
    # adapter takes are offered, and OAuth is not: nothing would ever renew its token.
    Scenario: what a credential is, is chosen and never read off its address
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'https://gitlab.example/acme/'}
        Then going on is not offered yet
        # Before a field lower in the dialog is chosen, which scrolls it.
        And the dialog shows its scrollbar and its first label whole
        And the dialog offers {'A token'}
        And the dialog does not offer {'An OAuth token'}
        When I choose it to be {'TOKEN'}
        Then going on is offered
        And no two fields of the dialog overlap

    Scenario: a token in the vault is typed into a terminal on the machine, after the check
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'https://gitlab.example/acme/'}
        And I choose it to be {'TOKEN'}
        And I go on
        And I choose {'I type it into a terminal; it goes into the vault'}
        Then it says {'a terminal opens where you type it'}
        When I go on
        Then it says {'This can be added'}
        And nothing was declared
        When I add it
        Then it was declared as {'TOKEN'} for {'https://gitlab.example/acme/'}, kept in {'VAULT'}
        And a terminal runs {'porelo credentials declare --id=token-gitlab-example --instance=git@https://gitlab.example/acme/ --holder=PERSON --kind=token'} on the machine

    # The one secret this interface carries: a private key of this computer, sent once into the vault.
    Scenario: an ssh key of this computer is filled from its file and sent into the vault
        Given this computer has the key {'id_work'}
        And the file dialog will answer with the key {'id_work'}
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key on this computer, sent into the vault'}
        And I fill the key from a file
        And I go on
        And I add it
        Then the machine was given a key by {'porelo credentials declare --id=ssh-key-gitlab-example --instance=git@ssh://gitlab.example/ --holder=PERSON --kind=ssh-key'}
        And the status line mentions {'is stored on'}

    # Only the private key is sent: the machine works out the public half, and a public one stored in
    # its place would be refused at the first fetch, far from where the wrong file was chosen.
    Scenario: the public half chosen from this computer is refused before anything is sent
        Given this computer has the key {'id_work'}
        And the file dialog will answer with the key {'id_work.pub'}
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key on this computer, sent into the vault'}
        And I fill the key from a file
        Then it says {'That is the public half of a key'}
        And the private key field is empty
        And going on is not offered yet
        And nothing was given to the machine

    Scenario: pasted text that is no key at all is refused, and leaves the field
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key on this computer, sent into the vault'}
        And I paste the private key {'hunter2'}
        Then what a walk writes down does not hold {'hunter2'}
        And the {'connection-private-key'} is blanked in a walk's picture
        When I go on
        Then it says {'That is not a private key'}
        And the wizard is at step {'2'}
        And the private key field is empty
        And nothing was declared

    # Going back keeps every description and never a secret.
    Scenario: going back from the check takes the pasted key out of its field
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key on this computer, sent into the vault'}
        And I paste a private key
        And I go on
        Then the wizard is at step {'3'}
        When I go back
        Then the wizard is at step {'2'}
        And the private key field is empty

    # The machine says which files are keys — that takes reading them, and they stay there. Only one
    # with its private half is offered: ssh signs with that file.
    Scenario: a key already on the machine is picked from its list and used where it lies
        Given the machine has the key {'/home/me/.ssh/id_ed25519'}
        And the machine has only the public half of {'/home/me/.ssh/company_key'}
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key already on the machine'}
        Then the dialog offers {'/home/me/.ssh/id_ed25519'}
        And the dialog does not offer {'/home/me/.ssh/company_key'}
        And going on is not offered yet
        When I choose {'/home/me/.ssh/id_ed25519'}
        Then it says {'me@laptop'}
        When I go on
        And I add it
        Then it was declared with the key {'/home/me/.ssh/id_ed25519'}
        And it says {'Its secret is already where you said'}

    # The machine reads the file from its own disk: nothing of the key passes through here.
    Scenario: a key already on the machine is copied into the vault by the machine
        Given the machine has the key {'/home/me/.ssh/id_ed25519'}
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key already on the machine'}
        And I choose {'/home/me/.ssh/id_ed25519'}
        And I choose {'It is copied into the vault'}
        And I go on
        And I add it
        Then it was declared into the vault from the file {'/home/me/.ssh/id_ed25519'}
        And the machine ran {'porelo credentials declare --id=ssh-key-gitlab-example --instance=git@ssh://gitlab.example/ --holder=PERSON --kind=ssh-key --from-file=/home/me/.ssh/id_ed25519'} with nothing on its standard input

    # A key for another account or another repository looks good until the first fetch; only the
    # machine can ask the forge, and what the forge says is put beside the key.
    Scenario: the check says who a key logs in as
        Given the machine has the key {'/home/me/.ssh/id_ed25519'}
        And the forge says {'/home/me/.ssh/id_ed25519'} logs in as {'Hi fuinorg/utils4j!'}
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://github.com/'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key already on the machine'}
        And I choose {'/home/me/.ssh/id_ed25519'}
        And I go on
        Then it says {'Hi fuinorg/utils4j!'}

    Scenario: a machine without a private key says so, rather than showing an empty list
        Given the machine has only the public half of {'/home/me/.ssh/company_key'}
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key already on the machine'}
        Then it says {'This machine has no private key'}
        And going on is not offered yet

    # A Porelo older than the listing is not a machine without keys: the path is typed, and why is said.
    Scenario: a machine that cannot list its keys takes a typed path, never its public half
        Given the machine cannot list its keys
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And it is kept in the file {'/home/me/.ssh/id_work.pub'} on the machine
        Then it says {'cannot list its keys yet, so its path is typed'}
        And it says {'That is the public half'}
        And going on is not offered yet

    # A space after the name is not a different file: the check and what is sent read the same path.
    Scenario: a public half typed with a space after it is still the public half
        Given the machine cannot list its keys
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And it is kept in the file {'/home/me/.ssh/id_work.pub '} on the machine
        Then it says {'That is the public half'}
        And going on is not offered yet

    Scenario: a variable the machine does not have is refused by the check
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'https://gitlab.example/acme/'}
        And I choose it to be {'TOKEN'}
        And I go on
        And I choose {'An environment variable on the machine'}
        And I name the variable {'GITLAB_TOKEN'}
        And I go on
        Then it says {'This cannot be added yet'}
        And adding it is not offered yet

    # Typing moves faster than a machine answers: only the answer to what is on screen counts.
    Scenario: an answer to an earlier check never replaces the answer to the one on screen
        Given the machine has the variable {'GITLAB_PASSWORD'}
        And the machine answers each check only when told
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'https://gitlab.example/acme/'}
        And I choose it to be {'TOKEN'}
        And I go on
        And I choose {'An environment variable on the machine'}
        And I name the variable {'GITLAB_TOKEN'}
        And I go on
        And I go back
        And I name the variable {'GITLAB_PASSWORD'}
        And I go on
        And the machine answers the later check, then the earlier one
        And I add it
        Then it was declared as {'TOKEN'} for {'https://gitlab.example/acme/'}, kept in {'ENVIRONMENT'}

    Scenario: a login and password in the vault have the password typed at the machine
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'https://gitlab.example/acme/'}
        And I choose it to be {'BASIC'}
        And I name the user {'me'}
        And I go on
        And I choose {'I type the password into a terminal; it goes into the vault'}
        And I go on
        And I add it
        Then a terminal runs {'porelo credentials declare --id=basic-me-gitlab-example --instance=git@https://gitlab.example/acme/ --holder=PERSON --account=me --kind=basic'} on the machine

    # A vault that is not there is made at the machine, from the check, and then asked about again.
    Scenario: an account without a vault is sent to make one, and checked again
        Given the machine has no store yet
        And the machine is reached over ssh as {'alice@vm'}
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'https://gitlab.example/acme/'}
        And I choose it to be {'TOKEN'}
        And I go on
        And I choose {'I type it into a terminal; it goes into the vault'}
        And I go on
        Then it says {'no vault yet'}
        And adding it is not offered yet
        When I make the vault from the check
        Then a terminal runs {'ssh -t alice@vm porelo vault init'} on the machine
        When the unlock terminal ends and is put away
        Then the machine was asked again whether it would work

    Scenario: a shut vault is opened from the check, and checked again
        Given the store is shut
        And the machine is reached over ssh as {'alice@vm'}
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'https://gitlab.example/acme/'}
        And I choose it to be {'TOKEN'}
        And I go on
        And I choose {'I type it into a terminal; it goes into the vault'}
        And I go on
        Then it says {'the vault is shut'}
        When I open the vault from the check
        Then a terminal runs {'ssh -t alice@vm porelo vault unlock'} on the machine
        When the unlock terminal ends and is put away
        Then the machine was asked again whether it would work

    Scenario: leaving the wizard declares nothing
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'https://gitlab.example/acme/'}
        And I choose it to be {'TOKEN'}
        And I go on
        And I choose {'I type it into a terminal; it goes into the vault'}
        And I go on
        And I choose {'Leave it'}
        Then nothing was declared


    # Removing is rarely needed, so it stands in the menu of the row it is about.
    Scenario: adding stands in the view, removing in the menu of its row
        Given the machine holds {'key-github'} for {'ssh://github.com'} as a key in the vault
        When I choose the command {'Connections — how this machine connects out'}
        Then adding a connection is offered
        And removing stands in the menu of {'key-github'}
        When I add a connection to {'https://gitlab.example/acme/'}
        Then the dialog offers {'A token'}

    Scenario: removing asks first, and says that the secret goes too
        Given the machine holds {'key-github'} for {'ssh://github.com'} as a key in the vault
        When I choose the command {'Connections — how this machine connects out'}
        And I begin removing the credential {'key-github'}
        Then it says {'Remove key-github?'}
        And it says {'its secret is deleted from the vault. This cannot be undone.'}
        And no secret was asked to go

    Scenario: removing a credential of the vault takes its secret with it
        Given the machine holds {'key-github'} for {'ssh://github.com'} as a key in the vault
        When I choose the command {'Connections — how this machine connects out'}
        And I remove the credential {'key-github'}
        Then it says {'Removed key-github. Its secret is deleted from the vault.'}
        And the secret {'credential/key-github'} was asked to go

    # The record is gone by then, so nothing lists the secret any more: only this offers it again.
    Scenario: a secret that could not be deleted is said to lie there still, and can be tried again
        Given the machine holds {'key-github'} for {'ssh://github.com'} as a key in the vault
        And the machine refuses to delete a secret with {'GRANTED'}
        When I choose the command {'Connections — how this machine connects out'}
        And I remove the credential {'key-github'}
        Then it says {'Porelo no longer uses key-github, but its secret still lies in the vault.'}
        And it says {'porelo vault remove credential/key-github'}
        And it does not say {'Removed key-github'}
        Given the machine deletes secrets again
        When I delete the secret that was left
        Then it says {'Removed key-github. Its secret is deleted from the vault.'}


    # What was sent leaves this interface whether or not storing worked, and the way to try again
    # stays on screen.
    Scenario: a key that could not be stored leaves the way to try again
        Given storing on the machine will fail
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key on this computer, sent into the vault'}
        And I paste a private key
        And I go on
        And I add it
        Then the status line mentions {'Storing the key did not work'}
        And the way to store it is still offered
        And nothing pasted is left on screen

    # Trying again from what stays on screen refuses a public half the same way the wizard does.
    Scenario: trying again with a public half is refused beside the way to try again
        Given storing on the machine will fail
        When I choose the command {'Connections — how this machine connects out'}
        And I add a connection to {'ssh://gitlab.example'}
        And I choose it to be {'SSH_KEY'}
        And I go on
        And I choose {'A key on this computer, sent into the vault'}
        And I paste a private key
        And I go on
        And I add it
        And I paste {'ssh-ed25519 AAAAC3Nza me@work'} and send it
        Then the way to store it says {'That is the public half of a key'}
        And nothing pasted is left on screen
        And the {'store-paste'} is blanked in a walk's picture

    # The machine's credentials page carries its destinations as a card of its own, read the same way.
    Scenario: while the machine is asked, the destinations card on the credentials page says what is being read
        Given the machine declares the destination {'weather'} at {'https://api.weather.example/v1'}
        And the machine is slow to answer
        When I choose the command {'Connections — how this machine connects out'}
        Then it shows that it is reading {'which destinations this machine declares'}
        When the machine has answered
        Then it no longer shows that it is reading
        And it says {'weather'}
