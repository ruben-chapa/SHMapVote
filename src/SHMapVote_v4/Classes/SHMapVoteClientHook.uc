class SHMapVoteClientHook extends ReplicationInfo;

var PlayerController PlayerOwner;
var string PackListCSV;
var int DefaultColumns;
var bool bAutoFocusSearch;
var bool bShowRatingTotals; // MutSHMapVote.bShowRatingTotals: players see like/dislike totals
var string CurrentMapName;
var int MyCurrentMapVote; // 0 = none, 1 = Up, -1 = Down
var int MyMapVote;  // Map index of this player's vote as the server recorded it, -1 = none
var int MyGameVote; // Game type index of that vote, -1 = none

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

// This player's own rating of each map by xVoting map index (1 = like,
// -1 = dislike, 0 = none), so the vote window can rate any selected map.
var array<int> MyVotes;         // client
var int MyVoteSendPos;          // server: next SHMapRatingsStore.PlayerVotes entry to check
var string MyHash;              // server: this player's hash, as the store keys votes
var float LastRateTime;         // server: when MutSHMapVote.RateMap last recorded a rating for this player
var array<string> QueuedMaps;   // server: ratings that came too fast, recorded by MutSHMapVote's Timer
var array<int> QueuedVotes;     // server: the vote for each QueuedMaps entry

replication
{
    reliable if ( Role == ROLE_Authority )
        PlayerOwner, PackListCSV, DefaultColumns, bAutoFocusSearch, bShowRatingTotals, CurrentMapName, MyCurrentMapVote,
        MyMapVote, MyGameVote;

    reliable if ( Role == ROLE_Authority )
        ClientOpenSHVote, ClientReceiveRatings, ClientUpdateRating, ClientReceiveMyVotes, ClientUpdateMyVote;

    reliable if ( Role < ROLE_Authority )
        ServerRateCurrentMap, ServerRequestRatings, ServerRateMap;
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

    GC.MapVotingMenu = "SHMapVote_v4.SHMapVotingPage";
    if ( OrigCustomMapVotingMenu != "" )
        GC.SetPropertyText("CustomMapVotingMenu", "SHMapVote_v4.SHMapVotingPage");

    bHooked = True;
    Log("SHMapVote: hooked MapVotingMenu -> SHMapVote_v4.SHMapVotingPage", 'SHMapVote');
}

// Server only: copy this player's map vote from xVoting, so the vote window can
// mark it after being reopened, and only once the server has accepted the vote.
function Tick(float DeltaTime)
{
    local VotingReplicationInfo VRI;

    if ( PlayerOwner == None )
        return;

    VRI = VotingReplicationInfo(PlayerOwner.VoteReplicationInfo);
    if ( VRI == None )
        return;

    if ( MyMapVote != VRI.MapVote )
        MyMapVote = VRI.MapVote;
    if ( MyGameVote != VRI.GameVote )
        MyGameVote = VRI.GameVote;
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

// Server: rate any map in the vote list (the map selected in the vote window).
function ServerRateMap(int MapIdx, int VoteVal)
{
    local MutSHMapVote Mut;
    local PlayerController PC;

    // MutSHMapVote.RateMap limits how fast ratings are recorded
    PC = PlayerOwner;
    if ( PC == None )
        PC = PlayerController(Owner);
    Mut = FindMutator();
    if ( PC != None && Mut != None )
        Mut.RateMapByIndex(PC, MapIdx, VoteVal);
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
    MyVoteSendPos = 0;
    GotoState('SendingRatings');
}

// Server: sends up to 16 of this player's own ratings as "MapIndex:Vote,"
// entries, checking at most 400 stored votes per call. Returns True while
// there are more to check.
function bool SendMyVotesChunk()
{
    local MutSHMapVote Mut;
    local PlayerController PC;
    local string Packed;
    local int n, Checked, MapIdx;

    Mut = FindMutator();
    if ( Mut == None || Mut.RatingsStore == None )
        return False;
    if ( MyHash == "" )
    {
        PC = PlayerOwner;
        if ( PC == None )
            PC = PlayerController(Owner);
        MyHash = Mut.GetPlayerHashSafe(PC);
        if ( MyHash == "" )
            return False;
    }

    while ( MyVoteSendPos < Mut.RatingsStore.PlayerVotes.Length && n < 16 && Checked < 400 )
    {
        if ( Mut.RatingsStore.PlayerVotes[MyVoteSendPos].PlayerHash ~= MyHash )
        {
            MapIdx = Mut.VoteIndexOfMap(Mut.RatingsStore.PlayerVotes[MyVoteSendPos].MapName);
            if ( MapIdx >= 0 )
            {
                Packed $= MapIdx $ ":" $ Mut.RatingsStore.PlayerVotes[MyVoteSendPos].Vote $ ",";
                n++;
            }
        }
        MyVoteSendPos++;
        Checked++;
    }
    if ( Packed != "" )
        ClientReceiveMyVotes(Packed);
    return MyVoteSendPos < Mut.RatingsStore.PlayerVotes.Length;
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
    while ( SendMyVotesChunk() )
        Sleep(0.1);
    GotoState('');
}

simulated function ClientReceiveMyVotes(string Packed)
{
    local array<string> Entries, Parts;
    local int i;

    Split(Packed, ",", Entries);
    for ( i = 0; i < Entries.Length; i++ )
    {
        if ( Split(Entries[i], ":", Parts) == 2 )
            SetMyMapVote(int(Parts[0]), int(Parts[1]));
    }
    RatingsSerial++;
}

// The server recorded this player's rating of a map.
simulated function ClientUpdateMyVote(int MapIdx, int VoteVal)
{
    SetMyMapVote(MapIdx, VoteVal);
    RatingsSerial++;
}

simulated function SetMyMapVote(int MapIdx, int VoteVal)
{
    if ( MapIdx < 0 || MapIdx > 16383 )
        return;
    if ( MapIdx >= MyVotes.Length )
        MyVotes.Length = MapIdx + 1;
    MyVotes[MapIdx] = VoteVal;
}

simulated function int GetMyMapVote(int MapIdx)
{
    if ( MapIdx >= 0 && MapIdx < MyVotes.Length )
        return MyVotes[MapIdx];
    return 0;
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

// Someone rated a map: its new totals.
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
        GC.OpenMenu("SHMapVote_v4.SHMapVotingPage");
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
    MyMapVote=-1
    MyGameVote=-1
    bOnlyRelevantToOwner=True
    bAlwaysRelevant=False
    RemoteRole=ROLE_SimulatedProxy
    bNetNotify=True
}
