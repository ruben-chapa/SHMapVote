// xVoting's map list box, making one of our lists for each game type instead
// of xVoting's list: an SHMapVoteRatingsMapList (Votes, Likes and Dislikes
// columns) when the server shows rating totals (MutSHMapVote.bShowRatingTotals),
// otherwise an SHMapVoteMapList (Votes column).
class SHMapVoteMapListBox extends MapVoteMultiColumnListBox;

// The list class to make for each game type.
function class<SHMapVoteMapList> GetListClass()
{
    local SHMapVoteClientHook Hook;

    Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    if ( Hook != None && Hook.bShowRatingTotals )
        return class'SHMapVoteRatingsMapList';
    return class'SHMapVoteMapList';
}

function LoadList(VotingReplicationInfo LoadVRI)
{
    local int i, g;
    local class<SHMapVoteMapList> ListClass;

    ListClass = GetListClass();
    // The box gives a new list these column widths; use the list's own.
    HeaderColumnPerc = ListClass.default.InitColumnPerc;

    ListArray.Length = LoadVRI.GameConfig.Length;
    for ( i = 0; i < LoadVRI.GameConfig.Length; i++ )
    {
        ListArray[i] = new ListClass;
        ListArray[i].LoadList(LoadVRI, i);
        if ( LoadVRI.GameConfig[i].GameClass ~= PlayerOwner().GameReplicationInfo.GameClass )
            g = i;
    }
    ChangeGameType(g);
}

function Free()
{
    local int i;

    for ( i = 0; i < ListArray.Length; i++ )
    {
        if ( SHMapVoteRatingsMapList(ListArray[i]) != None )
            SHMapVoteRatingsMapList(ListArray[i]).Hook = None;
    }
    Super.Free();
}

defaultproperties
{
    // Right-click "View Screenshot and Description": xVoting's window, but
    // with the picture inside its frame (see SHMapInfoPage)
    MapInfoPage="SHMapVote_v3.SHMapInfoPage"
}
