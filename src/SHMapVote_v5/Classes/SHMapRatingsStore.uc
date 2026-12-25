// Map ratings, in [Ratings SHMapRatingsStore] in System/SHMapRatings.ini. A
// PerObjectConfig section has no package name in it, so the ratings carry over
// when the code package gets a new name.
class SHMapRatingsStore extends Object
    config(SHMapRatings)
    PerObjectConfig;

struct MapRating
{
    var string MapName;
    var int Up;
    var int Down;
    var int TimesPlayed;
    var int UniqueRaters;
    var string LastPlayed;
};

struct PlayerMapVote
{
    var string MapName;
    var string PlayerHash;
    var int Vote; // 1 = Thumbs Up, -1 = Thumbs Down
};

var config array<MapRating> Ratings;
var config array<PlayerMapVote> PlayerVotes;
var bool bDirty; // a rating changed since the last SaveConfig; MutSHMapVote saves it from its Timer
var SHMapRatingsStore Instance; // the one store, see Get

// The store, made once and shared: a second new() with the same name would
// replace the object in place.
static function SHMapRatingsStore Get()
{
    local SHMapRatingsStore S;

    if ( default.Instance == None )
    {
        S = new(None, "Ratings") class'SHMapRatingsStore';
        // Older versions named the section after the code package
        if ( S.Ratings.Length == 0 && S.PlayerVotes.Length == 0 )
            Log("no ratings in [Ratings SHMapRatingsStore] (SHMapRatings.ini). After a manual upgrade from v4 or older: stop the server, delete the [Ratings SHMapRatingsStore] section if the server has written one, then rename the [SHMapVote_vN.SHMapRatingsStore] section to [Ratings SHMapRatingsStore].", 'SHMapVote');
        default.Instance = S;
    }
    return default.Instance;
}

function int FindMapIndex(string MapName)
{
    local int i;

    for ( i = 0; i < Ratings.Length; i++ )
    {
        if ( Ratings[i].MapName ~= MapName )
            return i;
    }
    return -1;
}

function int FindOrAddMap(string MapName)
{
    local int idx;

    idx = FindMapIndex(MapName);
    if ( idx >= 0 )
        return idx;

    idx = Ratings.Length;
    Ratings.Length = idx + 1;
    Ratings[idx].MapName = MapName;
    Ratings[idx].Up = 0;
    Ratings[idx].Down = 0;
    Ratings[idx].TimesPlayed = 0;
    Ratings[idx].UniqueRaters = 0;
    Ratings[idx].LastPlayed = "";
    return idx;
}

function int FindPlayerVoteIndex(string MapName, string PlayerHash)
{
    local int i;

    for ( i = 0; i < PlayerVotes.Length; i++ )
    {
        if ( PlayerVotes[i].MapName ~= MapName && PlayerVotes[i].PlayerHash ~= PlayerHash )
            return i;
    }
    return -1;
}

function int GetPlayerVote(string MapName, string PlayerHash)
{
    local int idx;

    if ( MapName == "" || PlayerHash == "" )
        return 0;

    idx = FindPlayerVoteIndex(MapName, PlayerHash);
    if ( idx >= 0 )
        return PlayerVotes[idx].Vote;
    return 0;
}

function RecordMatchPlayed(string MapName, string DateStr)
{
    local int idx;

    if ( MapName == "" )
        return;

    idx = FindOrAddMap(MapName);
    Ratings[idx].TimesPlayed++;
    if ( DateStr != "" )
        Ratings[idx].LastPlayed = DateStr;
    SaveConfig();
}

// Returns: 0 = unchanged, 1 = new vote recorded, 2 = existing vote flipped
function int RecordPlayerVote(string MapName, string PlayerHash, int NewVote, string DateStr)
{
    local int mIdx, pIdx, OldVote;

    if ( MapName == "" || PlayerHash == "" || (NewVote != 1 && NewVote != -1) )
        return 0;

    mIdx = FindOrAddMap(MapName);
    if ( DateStr != "" && Ratings[mIdx].LastPlayed == "" )
        Ratings[mIdx].LastPlayed = DateStr;

    pIdx = FindPlayerVoteIndex(MapName, PlayerHash);
    if ( pIdx >= 0 )
    {
        OldVote = PlayerVotes[pIdx].Vote;
        if ( OldVote == NewVote )
            return 0;

        if ( OldVote == 1 )
            Ratings[mIdx].Up = Max(0, Ratings[mIdx].Up - 1);
        else if ( OldVote == -1 )
            Ratings[mIdx].Down = Max(0, Ratings[mIdx].Down - 1);

        if ( NewVote == 1 )
            Ratings[mIdx].Up++;
        else
            Ratings[mIdx].Down++;

        PlayerVotes[pIdx].Vote = NewVote;
        bDirty = True;
        return 2;
    }

    pIdx = PlayerVotes.Length;
    PlayerVotes.Length = pIdx + 1;
    PlayerVotes[pIdx].MapName = MapName;
    PlayerVotes[pIdx].PlayerHash = PlayerHash;
    PlayerVotes[pIdx].Vote = NewVote;

    if ( NewVote == 1 )
        Ratings[mIdx].Up++;
    else
        Ratings[mIdx].Down++;

    Ratings[mIdx].UniqueRaters++;
    bDirty = True;
    return 1;
}
