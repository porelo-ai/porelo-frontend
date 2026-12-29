# The Feature line is the report row: one short sentence, 70 characters at most,
# saying what this file tests. It is the group name in every surface CI renders.
Feature: Raising and dropping the forward that reaches a machine

    Background:
        Given a backend with work on it
        And the app is running
        And I go to the work

    Scenario: a machine reached over ssh has its forward raised here
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        Then the forward was raised for {'the build machine'}
        And the machine {'the build machine'} says the forward is raised here

    Scenario: a machine whose socket is already forwarded has nothing raised for it
        When I watch another machine called {'elsewhere'}
        Then nothing was raised for {'elsewhere'}
        And the machine {'elsewhere'} does not say the forward is raised here

    Scenario: a forward that cannot be raised says what the transport said
        Given raising a forward will fail with {'Host key verification failed.'}
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        Then the machine {'the build machine'} says {'This computer does not know user@build.example.test’s SSH host key yet, or it changed.'}

    # A machine that answered yesterday and does not today is usually a daemon nobody started.
    Scenario: a watched machine that is silent can be started from its menu, once somebody agrees
        Given nothing answers on that machine
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        And I switch to the machine {'the build machine'}
        And I ask to start Porelo on this machine
        Then nothing was started on that machine
        When I agree to start it
        Then the machine was asked to start {'setsid porelod'}
        And the session recorded {'Start Porelo on user@build.example.test'}
        And the machine {'the build machine'} answers again

    Scenario: a start nobody agreed to runs nothing
        Given nothing answers on that machine
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        And I switch to the machine {'the build machine'}
        And I ask to start Porelo on this machine
        And I do not agree to start it
        Then nothing was started on that machine
        When the machine can answer again
        Then the machine {'the build machine'} answers again

    # Harm: a start that failed is forgotten with the page it was asked on.
    Scenario: a start that failed waits under what needs a person
        Given nothing answers on that machine
        And starting Porelo will fail with {'no porelod is installed there'}
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        And I switch to the machine {'the build machine'}
        And I ask to start Porelo on this machine
        And I agree to start it
        And I go to what needs a person
        Then a failed operation waits saying {'no porelod is installed there'}

    Scenario: a machine that answers is offered no start at all
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        And I switch to the machine {'the build machine'}
        And I open the command finder
        Then the command {'Start Porelo on this machine'} is unavailable because {'already answering'}

    Scenario: a machine somebody else forwards is offered no start, because there is no host
        When I watch another machine called {'elsewhere'}
        And I switch to the machine {'elsewhere'}
        And I open the command finder
        Then the command {'Start Porelo on this machine'} is unavailable because {'somebody else'}

    # Stopping is the other half of starting: a console can do it, so the interface can too. Since the
    # tasks run on without their daemon, what it costs is the watching and the questions nobody answers.
    Scenario: a machine that answers can be stopped from its menu, told first what stopping costs
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        And I switch to the machine {'the build machine'}
        And I ask to stop Porelo on this machine
        Then it says {'What runs there goes on running'}
        And it says {'nothing here watches it'}
        And it says {'goes unanswered and runs out'}
        And nothing was stopped on that machine
        When I agree to stop it
        Then the machine was asked to stop {'systemctl --user stop porelod'}
        And the session recorded {'Stop Porelo on user@build.example.test'}
        And the machine {'the build machine'} no longer answers
        When I open the command finder
        Then the command {'Start Porelo on this machine'} is offered
        When the machine can answer again
        Then the machine {'the build machine'} answers again

    Scenario: a stop nobody agreed to runs nothing
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        And I switch to the machine {'the build machine'}
        And I ask to stop Porelo on this machine
        And I do not agree to stop it
        Then nothing was stopped on that machine
        And the machine {'the build machine'} answers again

    Scenario: a machine that is not answering is offered no stop
        Given nothing answers on that machine
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        And I switch to the machine {'the build machine'}
        And I open the command finder
        Then the command {'Stop Porelo on this machine'} is unavailable because {'not answering'}
        When the machine can answer again
        Then the machine {'the build machine'} answers again

    Scenario: a machine somebody else forwards is offered no stop, because there is no host
        When I watch another machine called {'elsewhere'}
        And I switch to the machine {'elsewhere'}
        And I open the command finder
        Then the command {'Stop Porelo on this machine'} is unavailable because {'somebody else'}

    Scenario: closing the interface leaves no forward it raised still running
        When the machine {'the build machine'} is added, reached over ssh as {'user@build.example.test'}
        And I close the interface
        Then no forward this interface raised is still running

    Scenario: a forward the interface did not raise is never torn down by it
        When I watch another machine called {'elsewhere'}
        And I close the interface
        Then nothing was torn down for {'elsewhere'}

    # What adding a user to a machine wrote on this computer is offered for removal when it is forgotten, and
    # only offered: the Host entry in exactly the form this window writes. A machine has no key of its own
    # any more; the person's one key stays.
    Scenario: forgetting a machine offers the Host entry this window wrote for it, and removes it not unasked
        Given the machine {'build'} is reached through a Host entry this window wrote
        And I switch to the machine {'build'}
        When I ask to forget this machine
        Then it says {'Also remove Host porelo-build from ~/.ssh/config'}
        When I forget it
        Then the ssh config still has the Host {'porelo-build'}

    Scenario: forgetting a machine removes the Host entry this window wrote for it when asked
        Given the machine {'build'} is reached through a Host entry this window wrote
        And I switch to the machine {'build'}
        When I ask to forget this machine
        And I also remove its Host entry
        And I forget it
        Then the ssh config no longer has the Host {'porelo-build'}
        And the ssh config as it was before is kept

    Scenario: a Host entry written by hand is never offered for removal
        Given the machine {'handmade'} is reached through a Host entry written by hand
        And I switch to the machine {'handmade'}
        When I ask to forget this machine
        And I forget it
        Then the ssh config still has the Host {'handmade'}
        And the machine {'handmade'} is no longer watched

    # One name wherever it is offered, and asked first: what forgetting does is said before it is done.
    Scenario: forgetting a machine says what it does, and does nothing before it is agreed to
        Given the machine {'handmade'} is reached through a Host entry written by hand
        And I switch to the machine {'handmade'}
        When I ask to forget this machine
        Then it says {'This interface stops watching it and takes down the tunnel it raised to it. Nothing on the machine changes: its Porelo, its work and its vault stay as they are, and Add a machine… adds it again.'}
        And the machine {'handmade'} is still watched
        When I forget it
        Then the machine {'handmade'} is no longer watched

    Scenario: a forward whose login is refused explains why beside the machine on the machines page
        Given raising a forward will fail with {'Permission denied (publickey).'}
        When the machine {'build'} is reached through a Host entry this window wrote
        Then on the machines page {'build'} shows the refusal {'porelo-build accepted none of the keys your ssh agent offered'}
        And on the machines page {'build'} shows the refusal {'It would log in with ~/.ssh/porelo-build-agent'}
