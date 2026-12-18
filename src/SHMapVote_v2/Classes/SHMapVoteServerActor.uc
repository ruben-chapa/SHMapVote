class SHMapVoteServerActor extends Info;

var bool bRegistered;

event PostBeginPlay()
{
    Super.PostBeginPlay();

    if ( Level.NetMode == NM_Client )
        return;

    TryRegisterMutator();
    if ( !bRegistered )
        SetTimer(0.25, True);
}

event Timer()
{
    TryRegisterMutator();
    if ( bRegistered )
        SetTimer(0.0, False);
}

function TryRegisterMutator()
{
    local MutSHMapVote Existing;

    if ( bRegistered || Level.Game == None || Level.Game.BaseMutator == None )
        return;

    foreach DynamicActors(class'MutSHMapVote', Existing)
    {
        bRegistered = True;
        return;
    }

    Level.Game.AddMutator("SHMapVote_v2.MutSHMapVote", False);
    foreach DynamicActors(class'MutSHMapVote', Existing)
    {
        bRegistered = True;
        Log("SHMapVote: ServerActor registered MutSHMapVote", 'SHMapVote');
        return;
    }
}
