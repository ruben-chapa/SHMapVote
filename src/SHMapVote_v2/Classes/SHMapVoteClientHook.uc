class SHMapVoteClientHook extends ReplicationInfo;

var PlayerController PlayerOwner;
var string PackListCSV;
var int DefaultColumns;
var bool bAutoFocusSearch;
var bool bShowRatingTotals; // MutSHMapVote.bShowRatingTotals: players see like/dislike totals
var string CurrentMapName;
var int MyCurrentMapVote; // 0 = none, 1 = Up, -1 = Down

var bool bHooked;
var string OrigMapVotingMenu;
var string OrigCustomMapVotingMenu;

// Like and dislike totals by xVoting map index (the order of the vote window's
// map list), for the List view columns and "Sort: Likes". Client side.
var array<int> MapUps, MapDowns;
var int RatingsSerial;          // changes whenever the totals do
var bool bRatingsRequested;     // client: asked the server for the totals
var bool bRatingsSending;       // server: this client asked, so it gets updates too
var int RatingSendPos;          // server: next SHMapRatingsStore entry to send

replication
{
    reliable if ( Role == ROLE_Authority )
        PlayerOwner, PackListCSV, DefaultColumns, bAutoFocusSearch, bShowRatingTotals, CurrentMapName, MyCurrentMapVote;

    reliable if ( Role == ROLE_Authority )
        ClientOpenSHVote, ClientReceiveRatings, ClientUpdateRating;

    reliable if ( Role < ROLE_Authority )
        ServerRateCurrentMap, ServerRequestRatings;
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
    // Ask once the hook is owned here: the server only takes calls from the owner
    if ( bHooked && !bRatingsRequested && Owner != None )
    {
        bRatingsRequested = True;
        ServerRequestRatings();
    }
    if ( bHooked && bRatingsRequested )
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

    GC.MapVotingMenu = "SHMapVote_v2.SHMapVotingPage";
    if ( OrigCustomMapVotingMenu != "" )
        GC.SetPropertyText("CustomMapVotingMenu", "SHMapVote_v2.SHMapVotingPage");

    bHooked = True;
    Log("SHMapVote: hooked MapVotingMenu -> SHMapVote_v2.SHMapVotingPage", 'SHMapVote');
}

function ServerRateCurrentMap(int VoteVal)
{
    local MutSHMapVote Mut;
    local PlayerController PC;

    PC = PlayerOwner;
    if ( PC == None )
        PC = PlayerController(Owner);
    if ( PC == None )
        return;

    foreach DynamicActors(class'MutSHMapVote', Mut)
    {
        Mut.SubmitPlayerRating(PC, VoteVal);
        break;
    }
}

function MutSHMapVote FindMutator()
{
    local MutSHMapVote Mut;

    foreach DynamicActors(class'MutSHMapVote', Mut)
        return Mut;
    return None;
}

// Server: send this player the like and dislike totals of every rated map in
// the vote list, a few at a time (state SendingRatings).
function ServerRequestRatings()
{
    if ( bRatingsSending )
        return;
    bRatingsSending = True;
    RatingSendPos = 0;
    GotoState('SendingRatings');
}

// Server: sends up to 16 rated maps as "MapIndex:Up:Down," entries. Returns
// True while there are more to send.
function bool SendRatingsChunk()
{
    local MutSHMapVote Mut;
    local string Packed;
    local int n, MapIdx;

    // With bShowRatingTotals off, players get no totals at all
    Mut = FindMutator();
    if ( Mut == None || Mut.RatingsStore == None || !Mut.bShowRatingTotals )
        return False;

    while ( RatingSendPos < Mut.RatingsStore.Ratings.Length && n < 16 )
    {
        if ( Mut.RatingsStore.Ratings[RatingSendPos].Up > 0 || Mut.RatingsStore.Ratings[RatingSendPos].Down > 0 )
        {
            MapIdx = Mut.VoteIndexOfRating(RatingSendPos);
            if ( MapIdx >= 0 )
            {
                Packed $= MapIdx $ ":" $ Mut.RatingsStore.Ratings[RatingSendPos].Up
                    $ ":" $ Mut.RatingsStore.Ratings[RatingSendPos].Down $ ",";
                n++;
            }
        }
        RatingSendPos++;
    }
    if ( Packed != "" )
        ClientReceiveRatings(Packed);
    return RatingSendPos < Mut.RatingsStore.Ratings.Length;
}

state SendingRatings
{
Begin:
    while ( SendRatingsChunk() )
        Sleep(0.1);
    GotoState('');
}

simulated function ClientReceiveRatings(string Packed)
{
    local array<string> Entries, Parts;
    local int i;

    Split(Packed, ",", Entries);
    for ( i = 0; i < Entries.Length; i++ )
    {
        if ( Split(Entries[i], ":", Parts) == 3 )
            SetMapRating(int(Parts[0]), int(Parts[1]), int(Parts[2]));
    }
    RatingsSerial++;
}

// Someone rated the current map: its new totals.
simulated function ClientUpdateRating(int MapIdx, int Up, int Down)
{
    SetMapRating(MapIdx, Up, Down);
    RatingsSerial++;
}

simulated function SetMapRating(int MapIdx, int Up, int Down)
{
    if ( MapIdx < 0 || MapIdx > 16383 )
        return;
    if ( MapIdx >= MapUps.Length )
    {
        MapUps.Length = MapIdx + 1;
        MapDowns.Length = MapIdx + 1;
    }
    MapUps[MapIdx] = Up;
    MapDowns[MapIdx] = Down;
}

simulated function int GetMapUps(int MapIdx)
{
    if ( MapIdx >= 0 && MapIdx < MapUps.Length )
        return MapUps[MapIdx];
    return 0;
}

simulated function int GetMapDowns(int MapIdx)
{
    if ( MapIdx >= 0 && MapIdx < MapDowns.Length )
        return MapDowns[MapIdx];
    return 0;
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
        GC.OpenMenu("SHMapVote_v2.SHMapVotingPage");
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
    bShowRatingTotals=False
    MyCurrentMapVote=0
    bOnlyRelevantToOwner=True
    bAlwaysRelevant=False
    RemoteRole=ROLE_SimulatedProxy
    bNetNotify=True
}
