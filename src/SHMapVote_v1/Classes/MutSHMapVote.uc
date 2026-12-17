class MutSHMapVote extends Mutator
    config(SHMapVote);

var config array<string> PreviewPacks;
var config int DefaultColumns;
var config bool bAutoFocusSearch;

var string CachedPackCSV;

function PostBeginPlay()
{
    Super.PostBeginPlay();

    if ( PreviewPacks.Length == 0 )
        PreviewPacks[0] = "SHMapPack_Bow_v1.BowPreviewPack";

    if ( DefaultColumns != 3 && DefaultColumns != 4 )
        DefaultColumns = 3;

    CachedPackCSV = BuildPackCSV();
    SaveConfig();

    SetTimer(1.0, True);
    EnsureHooks();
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

function EnsureHooks()
{
    local Controller C;
    local PlayerController PC;
    local SHMapVoteClientHook H;

    for ( C = Level.ControllerList; C != None; C = C.NextController )
    {
        PC = PlayerController(C);
        if ( PC == None || PC.PlayerReplicationInfo == None || PC.PlayerReplicationInfo.bBot )
            continue;

        if ( FindHookFor(PC) == None )
        {
            H = Spawn(class'SHMapVoteClientHook', PC, , PC.Location);
            if ( H != None )
            {
                H.PlayerOwner = PC;
                H.PackListCSV = CachedPackCSV;
                H.DefaultColumns = DefaultColumns;
                H.bAutoFocusSearch = bAutoFocusSearch;
            }
        }
    }
}

function SHMapVoteClientHook FindHookFor(PlayerController PC)
{
    local SHMapVoteClientHook H;

    foreach DynamicActors(class'SHMapVoteClientHook', H)
    {
        if ( H.Owner == PC )
            return H;
    }
    return None;
}

function Mutate(string MutateString, PlayerController Sender)
{
    local SHMapVoteClientHook H;

    if ( MutateString ~= "shmapvote" || MutateString ~= "mapvote" )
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
    PreviewPacks(0)="SHMapPack_Bow_v1.BowPreviewPack"
    DefaultColumns=3
    bAutoFocusSearch=True
    FriendlyName="SH Visual Map Picker"
    Description="Replaces the stock Map Voting list with a visual thumbnail card grid and live search."
}
