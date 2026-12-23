class MutSHMapVote extends Mutator
    config(SHMapVote);

var config array<string> PreviewPacks;
var config int DefaultColumns;
var config bool bAutoFocusSearch;

var string CachedPackCSV;
var string CurrentMapName;
var SHMapRatingsStore RatingsStore;
var SHMapVoteBroadcastHandler VoteBH;
var bool bMatchPlayedRecorded;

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

    if ( Level.Game != None && Level.Game.BroadcastHandler != None )
    {
        VoteBH = Spawn(class'SHMapVoteBroadcastHandler', self);
        if ( VoteBH != None )
        {
            VoteBH.ParentMut = self;
            Level.Game.BroadcastHandler.RegisterBroadcastHandler(VoteBH);
        }
    }

    SetTimer(1.0, True);
    EnsureHooks();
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
    EnsureHooks();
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

function SubmitPlayerRating(PlayerController PC, int VoteVal)
{
    local string PHash, VoteLabel;
    local int Outcome;
    local SHMapVoteClientHook H;

    if ( PC == None || RatingsStore == None || (VoteVal != 1 && VoteVal != -1) )
        return;

    PHash = GetPlayerHashSafe(PC);
    if ( PHash == "" )
        return;

    Outcome = RatingsStore.RecordPlayerVote(CurrentMapName, PHash, VoteVal, FormatDate());

    H = FindHookFor(PC);
    if ( H != None )
        H.MyCurrentMapVote = VoteVal;

    if ( VoteVal == 1 )
        VoteLabel = "Thumbs Up";
    else
        VoteLabel = "Thumbs Down";

    if ( Outcome == 0 )
        PC.ClientMessage("SHMapVote: You already rated " $ CurrentMapName $ " " $ VoteLabel $ ".");
    else if ( Outcome == 2 )
        PC.ClientMessage("SHMapVote: Updated rating for " $ CurrentMapName $ " to " $ VoteLabel $ ".");
    else
        PC.ClientMessage("SHMapVote: Rated " $ CurrentMapName $ " " $ VoteLabel $ ". Thanks!");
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
        RatingsStore.SaveConfig();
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
    FriendlyName="SH Visual Map Picker & Ratings"
    Description="Visual thumbnail card-grid map voting with live search and in-game Thumbs Up/Down map ratings."
}
