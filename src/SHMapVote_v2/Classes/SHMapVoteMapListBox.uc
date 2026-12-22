// xVoting's map list box, making an SHMapVoteMapList (with the Votes column)
// for each game type instead of xVoting's list.
class SHMapVoteMapListBox extends MapVoteMultiColumnListBox;

// The list class to make for each game type.
function class<SHMapVoteMapList> GetListClass()
{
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

defaultproperties
{
    // Right-click "View Screenshot and Description": xVoting's window, but
    // with the picture inside its frame (see SHMapInfoPage)
    MapInfoPage="SHMapVote_v2.SHMapInfoPage"
}
