class SHMapVoteClientHook extends ReplicationInfo;

var PlayerController PlayerOwner;
var string PackListCSV;
var int DefaultColumns;
var bool bAutoFocusSearch;

var bool bHooked;
var string OrigMapVotingMenu;
var string OrigCustomMapVotingMenu;

replication
{
    reliable if ( Role == ROLE_Authority )
        PlayerOwner, PackListCSV, DefaultColumns, bAutoFocusSearch;

    reliable if ( Role == ROLE_Authority )
        ClientOpenSHVote;
}

simulated event PostBeginPlay()
{
    Super.PostBeginPlay();
    if ( PlayerOwner == None )
        PlayerOwner = PlayerController(Owner);
    if ( Level.NetMode != NM_DedicatedServer )
        SetTimer(0.25, True);
}

simulated event PostNetBeginPlay()
{
    Super.PostNetBeginPlay();
    if ( PlayerOwner != None && Owner == None )
        SetOwner(PlayerOwner);
    if ( Level.NetMode != NM_DedicatedServer )
        SetTimer(0.25, True);
}

simulated event PostNetReceive()
{
    if ( PlayerOwner != None && Owner == None )
        SetOwner(PlayerOwner);
    TryHookNow();
}

simulated function PlayerController ResolveLocalPC()
{
    local PlayerController PC;

    PC = PlayerOwner;
    if ( PC == None )
        PC = PlayerController(Owner);
    if ( PC == None && Level.NetMode == NM_Client )
        PC = Level.GetLocalPlayerController();
    return PC;
}

simulated event Timer()
{
    TryHookNow();
    if ( bHooked )
        SetTimer(0.0, False);
}

simulated function TryHookNow()
{
    local PlayerController PC;
    local GUIController GC;

    if ( Level.NetMode == NM_DedicatedServer || bHooked )
        return;

    PC = ResolveLocalPC();
    if ( PC == None || PC.Player == None )
        return;

    GC = GUIController(PC.Player.GUIController);
    if ( GC == None )
        return;

    ApplyClientHook(GC);
}

simulated function ApplyClientHook(GUIController GC)
{
    if ( GC == None || bHooked )
        return;

    OrigMapVotingMenu = GC.MapVotingMenu;
    OrigCustomMapVotingMenu = GC.GetPropertyText("CustomMapVotingMenu");

    GC.MapVotingMenu = "SHMapVote_v1.SHMapVotingPage";
    if ( OrigCustomMapVotingMenu != "" )
        GC.SetPropertyText("CustomMapVotingMenu", "SHMapVote_v1.SHMapVotingPage");

    bHooked = True;
    Log("SHMapVote: hooked MapVotingMenu -> SHMapVote_v1.SHMapVotingPage", 'SHMapVote');
}

simulated function ClientOpenSHVote()
{
    local PlayerController PC;
    local GUIController GC;

    PC = ResolveLocalPC();
    if ( PC == None || PC.Player == None )
        return;

    GC = GUIController(PC.Player.GUIController);
    if ( GC == None )
        return;

    ApplyClientHook(GC);

    if ( PC.VoteReplicationInfo != None && VotingReplicationInfo(PC.VoteReplicationInfo) != None )
    {
        VotingReplicationInfo(PC.VoteReplicationInfo).OpenWindow();
    }
    else if ( GC.FindMenuByClass(class'SHMapVotingPage') == None )
    {
        GC.OpenMenu("SHMapVote_v1.SHMapVotingPage");
    }
}

simulated event Destroyed()
{
    local PlayerController PC;
    local GUIController GC;

    if ( bHooked && Level.NetMode != NM_DedicatedServer )
    {
        PC = ResolveLocalPC();
        if ( PC != None && PC.Player != None )
        {
            GC = GUIController(PC.Player.GUIController);
            if ( GC != None )
            {
                if ( OrigMapVotingMenu != "" )
                    GC.MapVotingMenu = OrigMapVotingMenu;
                if ( OrigCustomMapVotingMenu != "" )
                    GC.SetPropertyText("CustomMapVotingMenu", OrigCustomMapVotingMenu);
            }
        }
        bHooked = False;
    }

    Super.Destroyed();
}

static function SHMapVoteClientHook FindHook(PlayerController PC)
{
    local SHMapVoteClientHook H;

    if ( PC == None )
        return None;

    foreach PC.DynamicActors(class'SHMapVoteClientHook', H)
    {
        if ( H.Owner == PC || H.PlayerOwner == PC )
            return H;
    }
    foreach PC.DynamicActors(class'SHMapVoteClientHook', H)
    {
        return H;
    }
    return None;
}

defaultproperties
{
    DefaultColumns=3
    bAutoFocusSearch=True
    bOnlyRelevantToOwner=True
    bAlwaysRelevant=False
    RemoteRole=ROLE_SimulatedProxy
    bNetNotify=True
}
