class MutSHMapVote extends Mutator
    config(SHMapVote);

var config array<string> PreviewPacks;
var config int DefaultColumns;
var config bool bAutoFocusSearch;
// Show players each map's like and dislike totals (List view columns, card
// counts, Sort: Likes). Off by default, so ratings don't bias map votes; when
// off, the server never sends the totals to players.
var config bool bShowRatingTotals;

var string CachedPackCSV;
var string CurrentMapName;
var SHMapRatingsStore RatingsStore;
var SHMapVoteBroadcastHandler VoteBH;
var BroadcastHandler LastChatHead;
var string LastChatChain;
var int ChatInserts;
var bool bMatchPlayedRecorded;
var array<int> RatingVoteIndex; // xVoting map index of each RatingsStore entry; -1 = not in the vote list, -2 = not looked up yet

function PostBeginPlay()
{
    Super.PostBeginPlay();

    if ( PreviewPacks.Length == 0 )
        PreviewPacks[0] = "SHMapPack_Bow_v2.BowPreviewPack";

    if ( DefaultColumns != 3 && DefaultColumns != 4 )
        DefaultColumns = 3;

    CachedPackCSV = BuildPackCSV();
    SaveConfig();

    CurrentMapName = ResolveCurrentMapName();
    Log("SHMapVote: current map is" @ CurrentMapName, 'SHMapVote');
    RatingsStore = new class'SHMapRatingsStore';

    SetTimer(1.0, True);
    EnsureChatHandler();
    EnsureHooks();
}

// Keeps a !like/!dislike handler in Level.Game's chain of chat handlers. It goes right after the
// first handler rather than at the end, so the commands only depend on that first handler passing
// chat on, not on every other mod's handler. Not in front of it, so the first handler's own
// Broadcast and BroadcastTeam still run. Adds a new one if something takes it out, and logs the
// chain when it changes.
function EnsureChatHandler()
{
    local BroadcastHandler Head;
    local Mutator M;
    local string Chain, Muts;
    local int Pos, i;

    if ( Level.Game == None || Level.Game.BroadcastHandler == None )
        return;
    Head = Level.Game.BroadcastHandler;

    Chain = DescribeChatChain(Pos);
    if ( Pos == 0 )
    {
        if ( ChatInserts < 10 )
        {
            if ( ChatInserts > 0 )
                Log("!like/!dislike chat handler was taken out of the chain, adding a new one", 'SHMapVote');
            ChatInserts++;
            InsertChatHandler(Head);
            Chain = DescribeChatChain(Pos);
        }
        else if ( ChatInserts == 10 )
        {
            ChatInserts++;
            Log("!like/!dislike chat handler keeps being taken out of the chain, no longer adding it again", 'SHMapVote');
        }
    }

    if ( Chain == LastChatChain && Head == LastChatHead )
        return;
    LastChatChain = Chain;
    LastChatHead = Head;

    if ( Pos == 0 )
        Chain $= " (!like/!dislike handler NOT in the chain)";
    Log("chat handlers: " $ Chain, 'SHMapVote');

    for ( M = Level.Game.BaseMutator; M != None && i < 32; M = M.NextMutator )
    {
        i++;
        if ( Muts != "" )
            Muts $= ", ";
        Muts $= string(M.Class);
    }
    Log("game " $ string(Level.Game.Class) $ ", mutators: " $ Muts, 'SHMapVote');
}

// Links a new handler in right after Head. Always a new one: a handler that Head can no longer
// reach may still be linked from somewhere else (for example from a head another mod is about to
// put back), so its link onward is left alone.
function InsertChatHandler(BroadcastHandler Head)
{
    local SHMapVoteBroadcastHandler NewBH;

    NewBH = Spawn(class'SHMapVoteBroadcastHandler', self);
    if ( NewBH == None )
        return;
    NewBH.ParentMut = self;
    NewBH.NextBroadcastHandler = Head.NextBroadcastHandler;
    Head.NextBroadcastHandler = NewBH;
    VoteBH = NewBH;
}

// The chat handler chain from Level.Game.BroadcastHandler, as class names. Pos is the place of the
// first live !like/!dislike handler in it (1 = first), 0 if there is none, -1 if the walk stopped
// at the cap (too long or a loop).
function string DescribeChatChain(out int Pos)
{
    local BroadcastHandler BH;
    local string S;
    local int i;

    Pos = 0;
    for ( BH = Level.Game.BroadcastHandler; BH != None; BH = BH.NextBroadcastHandler )
    {
        i++;
        if ( i > 32 )
        {
            Pos = -1;
            return S $ " -> ... (stopped after 32 handlers: too long or a loop)";
        }
        if ( S != "" )
            S $= " -> ";
        S $= string(BH.Class);
        if ( Pos == 0 && SHMapVoteBroadcastHandler(BH) != None && !BH.bDeleteMe )
            Pos = i;
    }
    return S;
}

function string ResolveCurrentMapName()
{
    local string S;
    local int DotIdx;

    // Use the loaded level's package name, as GameInfo.GetServerInfo() does.
    // This runs from PostBeginPlay while the new map is still starting, and
    // GetURLMap() can still return the previous map at that point.
    S = string(Level);
    DotIdx = InStr(S, ".");
    if ( DotIdx > 0 )
        S = Left(S, DotIdx);
    else
        S = GetURLMap(False);

    if ( Right(Caps(S), 4) == ".UT2" )
        S = Left(S, Len(S) - 4);
    return S;
}

function string FormatTwoDigits(int V)
{
    if ( V < 10 )
        return "0" $ string(V);
    return string(V);
}

function string FormatDate()
{
    return string(Level.Year) $ "-" $ FormatTwoDigits(Level.Month) $ "-" $ FormatTwoDigits(Level.Day);
}

function string BuildPackCSV()
{
    local int i;
    local string S;

    for ( i = 0; i < PreviewPacks.Length; i++ )
    {
        if ( PreviewPacks[i] == "" )
            continue;
        if ( S != "" )
            S $= ",";
        S $= PreviewPacks[i];
    }
    return S;
}

function Timer()
{
    EnsureChatHandler();
    EnsureHooks();
    ApplyQueuedRatings();
    SaveRatingsIfChanged();
}

// The store only marks itself changed when a rating is recorded; write
// SHMapRatings.ini at most once a second (and on map change, ServerTraveling).
function SaveRatingsIfChanged()
{
    if ( RatingsStore != None && RatingsStore.bDirty )
    {
        RatingsStore.SaveConfig();
        RatingsStore.bDirty = False;
    }
}

function string GetPlayerHashSafe(PlayerController PC)
{
    local string H;

    if ( PC == None )
        return "";
    H = PC.GetPlayerIDHash();
    if ( H == "" )
        H = PC.GetPlayerNetworkAddress();
    if ( H == "" && PC.PlayerReplicationInfo != None )
        H = PC.PlayerReplicationInfo.PlayerName;
    return H;
}

function EnsureHooks()
{
    local Controller C;
    local PlayerController PC;
    local SHMapVoteClientHook H;
    local string PHash;

    for ( C = Level.ControllerList; C != None; C = C.NextController )
    {
        PC = PlayerController(C);
        if ( PC == None || PC.PlayerReplicationInfo == None || PC.PlayerReplicationInfo.bBot )
            continue;

        if ( !bMatchPlayedRecorded && RatingsStore != None )
        {
            bMatchPlayedRecorded = True;
            RatingsStore.RecordMatchPlayed(CurrentMapName, FormatDate());
        }

        if ( FindHookFor(PC) == None )
        {
            H = Spawn(class'SHMapVoteClientHook', PC, , PC.Location);
            if ( H != None )
            {
                H.PlayerOwner = PC;
                H.PackListCSV = CachedPackCSV;
                H.DefaultColumns = DefaultColumns;
                H.bAutoFocusSearch = bAutoFocusSearch;
                H.bShowRatingTotals = bShowRatingTotals;
                H.CurrentMapName = CurrentMapName;
                if ( RatingsStore != None )
                {
                    PHash = GetPlayerHashSafe(PC);
                    H.MyCurrentMapVote = RatingsStore.GetPlayerVote(CurrentMapName, PHash);
                }
            }
        }
    }
}

function SHMapVoteClientHook FindHookFor(PlayerController PC)
{
    local SHMapVoteClientHook H;

    foreach DynamicActors(class'SHMapVoteClientHook', H)
    {
        if ( H.Owner == PC || H.PlayerOwner == PC )
            return H;
    }
    return None;
}

// The current map: !like / !dislike, mutate like / dislike, and the vote
// window's rate bar when no other map is selected.
function SubmitPlayerRating(PlayerController PC, int VoteVal)
{
    RateMap(PC, CurrentMapName, VoteVal);
}

// The map selected in the vote window, by xVoting map index.
function RateMapByIndex(PlayerController PC, int MapIdx, int VoteVal)
{
    local xVotingHandler VH;

    VH = xVotingHandler(Level.Game.VotingHandler);
    if ( VH == None || MapIdx < 0 || MapIdx >= VH.MapList.Length )
        return;
    RateMap(PC, VH.MapList[MapIdx].MapName, VoteVal);
}

// Every rating comes through here. A player gets at most four a second; a
// faster one is queued and recorded by the Timer (ApplyQueuedRatings), so the
// player's last click always counts and their buttons stay right.
function RateMap(PlayerController PC, string MapName, int VoteVal)
{
    local SHMapVoteClientHook H;
    local int i;

    if ( PC == None || RatingsStore == None || MapName == "" || (VoteVal != 1 && VoteVal != -1) )
        return;

    H = FindHookFor(PC);
    if ( H != None )
    {
        if ( H.LastRateTime > 0 && Level.TimeSeconds - H.LastRateTime < 0.25 )
        {
            QueueRating(H, MapName, VoteVal);
            return;
        }
        H.LastRateTime = Level.TimeSeconds;
        // This rating replaces one still queued for the same map
        for ( i = H.QueuedMaps.Length - 1; i >= 0; i-- )
        {
            if ( H.QueuedMaps[i] ~= MapName )
            {
                H.QueuedMaps.Remove(i, 1);
                H.QueuedVotes.Remove(i, 1);
            }
        }
    }
    RecordRating(PC, H, MapName, VoteVal);
}

function QueueRating(SHMapVoteClientHook H, string MapName, int VoteVal)
{
    local int i;

    for ( i = 0; i < H.QueuedMaps.Length; i++ )
    {
        if ( H.QueuedMaps[i] ~= MapName )
        {
            H.QueuedVotes[i] = VoteVal;
            return;
        }
    }
    if ( H.QueuedMaps.Length >= 16 )
        return; // nobody rates 16 maps in a second by hand
    i = H.QueuedMaps.Length;
    H.QueuedMaps.Length = i + 1;
    H.QueuedVotes.Length = i + 1;
    H.QueuedMaps[i] = MapName;
    H.QueuedVotes[i] = VoteVal;
}

function ApplyQueuedRatings()
{
    local SHMapVoteClientHook H;
    local PlayerController PC;
    local string MapName;
    local int VoteVal;

    foreach DynamicActors(class'SHMapVoteClientHook', H)
    {
        PC = H.PlayerOwner;
        if ( PC == None )
            PC = PlayerController(H.Owner);
        while ( H.QueuedMaps.Length > 0 )
        {
            MapName = H.QueuedMaps[0];
            VoteVal = H.QueuedVotes[0];
            H.QueuedMaps.Remove(0, 1);
            H.QueuedVotes.Remove(0, 1);
            if ( PC != None )
                RecordRating(PC, H, MapName, VoteVal);
        }
    }
}

function RecordRating(PlayerController PC, SHMapVoteClientHook H, string MapName, int VoteVal)
{
    local string PHash, VoteLabel, DateStr;
    local int Outcome, MapIdx;
    local bool bCurrent;

    PHash = GetPlayerHashSafe(PC);
    if ( PHash == "" )
        return;

    // Only the map being played gets a LastPlayed date
    bCurrent = (MapName ~= CurrentMapName);
    if ( bCurrent )
        DateStr = FormatDate();
    Outcome = RatingsStore.RecordPlayerVote(MapName, PHash, VoteVal, DateStr);

    if ( H != None )
    {
        if ( bCurrent )
            H.MyCurrentMapVote = VoteVal;
        MapIdx = VoteIndexOfMap(MapName);
        if ( MapIdx >= 0 )
            H.ClientUpdateMyVote(MapIdx, VoteVal);
    }
    if ( Outcome != 0 )
        SendMapRatingToAll(MapName);

    if ( VoteVal == 1 )
        VoteLabel = "Thumbs Up";
    else
        VoteLabel = "Thumbs Down";

    if ( Outcome == 0 )
        PC.ClientMessage("SHMapVote: You already rated " $ MapName $ " " $ VoteLabel $ ".");
    else if ( Outcome == 2 )
        PC.ClientMessage("SHMapVote: Updated rating for " $ MapName $ " to " $ VoteLabel $ ".");
    else
        PC.ClientMessage("SHMapVote: Rated " $ MapName $ " " $ VoteLabel $ ". Thanks!");
}

// The map's index in xVoting's map list, which is also its index in every
// player's vote window; -1 if it isn't in the list.
function int VoteIndexOfMap(string MapName)
{
    local xVotingHandler VH;
    local int i;

    VH = xVotingHandler(Level.Game.VotingHandler);
    if ( VH == None )
        return -1;
    for ( i = 0; i < VH.MapList.Length; i++ )
    {
        if ( VH.MapList[i].MapName ~= MapName )
            return i;
    }
    return -1;
}

// VoteIndexOfMap for RatingsStore entry R, looked up once per entry (entries
// are only ever added, so the positions don't change).
function int VoteIndexOfRating(int R)
{
    local xVotingHandler VH;

    if ( RatingsStore == None || R < 0 || R >= RatingsStore.Ratings.Length )
        return -1;
    VH = xVotingHandler(Level.Game.VotingHandler);
    if ( VH == None || VH.MapList.Length == 0 )
        return -1; // map list not loaded yet: look again next time
    while ( RatingVoteIndex.Length <= R )
        RatingVoteIndex[RatingVoteIndex.Length] = -2;
    if ( RatingVoteIndex[R] == -2 )
        RatingVoteIndex[R] = VoteIndexOfMap(RatingsStore.Ratings[R].MapName);
    return RatingVoteIndex[R];
}

// Send a map's new like and dislike totals to every player who has the others.
function SendMapRatingToAll(string MapName)
{
    local SHMapVoteClientHook H;
    local int R, MapIdx;

    if ( RatingsStore == None || !bShowRatingTotals )
        return;
    R = RatingsStore.FindMapIndex(MapName);
    MapIdx = VoteIndexOfRating(R);
    if ( MapIdx < 0 )
        return;
    foreach DynamicActors(class'SHMapVoteClientHook', H)
    {
        if ( H.bRatingsSending )
            H.ClientUpdateRating(MapIdx, RatingsStore.Ratings[R].Up, RatingsStore.Ratings[R].Down);
    }
}

static function string CsvField(string S)
{
    if ( InStr(S, ",") != -1 || InStr(S, "\"") != -1 )
        return "\"" $ Repl(S, "\"", "\"\"") $ "\"";
    return S;
}

function ExportCSV()
{
    local FileLog F;
    local int i, Total, Approval;

    if ( RatingsStore == None )
        return;

    F = Spawn(class'FileLog');
    if ( F == None )
        return;

    // UT2004 FileLog allows log/txt/html/htm extensions; writes UserLogs/MapRatings_csv.txt
    F.OpenLog("MapRatings_csv", "txt", True);
    F.Logf("MapName,Up,Down,Total,Approval%,TimesPlayed,UniqueRaters,LastPlayed");

    for ( i = 0; i < RatingsStore.Ratings.Length; i++ )
    {
        Total = RatingsStore.Ratings[i].Up + RatingsStore.Ratings[i].Down;
        Approval = 0;
        if ( Total > 0 )
            Approval = (RatingsStore.Ratings[i].Up * 100) / Total;

        F.Logf(
            CsvField(RatingsStore.Ratings[i].MapName) $ ","
            $ RatingsStore.Ratings[i].Up $ ","
            $ RatingsStore.Ratings[i].Down $ ","
            $ Total $ ","
            $ Approval $ ","
            $ RatingsStore.Ratings[i].TimesPlayed $ ","
            $ RatingsStore.Ratings[i].UniqueRaters $ ","
            $ CsvField(RatingsStore.Ratings[i].LastPlayed)
        );
    }

    F.CloseLog();
    F.Destroy();
}

function ServerTraveling(string URL, bool bItems)
{
    if ( RatingsStore != None )
    {
        ApplyQueuedRatings();
        RatingsStore.SaveConfig();
        RatingsStore.bDirty = False;
        ExportCSV();
    }
    Super.ServerTraveling(URL, bItems);
}

function Mutate(string MutateString, PlayerController Sender)
{
    local SHMapVoteClientHook H;

    if ( MutateString ~= "exportratings" && Sender != None && Sender.PlayerReplicationInfo != None && Sender.PlayerReplicationInfo.bAdmin )
    {
        ExportCSV();
        Sender.ClientMessage("Map ratings exported to UserLogs/MapRatings_csv.txt");
    }
    else if ( MutateString ~= "like" && Sender != None )
    {
        SubmitPlayerRating(Sender, 1);
    }
    else if ( MutateString ~= "dislike" && Sender != None )
    {
        SubmitPlayerRating(Sender, -1);
    }
    else if ( MutateString ~= "shmapvote" || MutateString ~= "mapvote" )
    {
        if ( Sender != None )
        {
            EnsureHooks();
            H = FindHookFor(Sender);
            if ( H != None )
                H.ClientOpenSHVote();
        }
    }

    Super.Mutate(MutateString, Sender);
}

defaultproperties
{
    PreviewPacks(0)="SHMapPack_Bow_v2.BowPreviewPack"
    DefaultColumns=3
    bAutoFocusSearch=True
    bShowRatingTotals=False
    FriendlyName="SH Visual Map Picker & Ratings"
    Description="Visual thumbnail card-grid map voting with live search and in-game Thumbs Up/Down map ratings."
}
