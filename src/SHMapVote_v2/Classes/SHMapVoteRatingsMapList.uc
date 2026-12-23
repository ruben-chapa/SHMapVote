// The text list in List view when the server shows rating totals
// (MutSHMapVote.bShowRatingTotals): SHMapVoteMapList with Likes and Dislikes
// columns added after Votes. The counts come from this player's
// SHMapVoteClientHook, which the server fills (see
// SHMapVoteClientHook.ClientReceiveRatings). Click a column heading to sort
// by it.
class SHMapVoteRatingsMapList extends SHMapVoteMapList;

var SHMapVoteClientHook Hook;

function SHMapVoteClientHook GetHook()
{
    // No Controller (so no PlayerOwner) until the list box shows this list
    if ( Hook == None && Controller != None )
        Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    return Hook;
}

function int MapUps(int MapIndex)
{
    if ( GetHook() != None )
        return Hook.GetMapUps(MapIndex);
    return 0;
}

function int MapDowns(int MapIndex)
{
    if ( GetHook() != None )
        return Hook.GetMapDowns(MapIndex);
    return 0;
}

// Columns 0-3 as in SHMapVoteMapList, then 4 Likes, 5 Dislikes.
function string CellText(int MapIndex, int Column)
{
    switch ( Column )
    {
        case 4: return string(MapUps(MapIndex));
        case 5: return string(MapDowns(MapIndex));
    }
    return Super.CellText(MapIndex, Column);
}

function string SortText(int MapIndex, int Column)
{
    // Stored as 999999 minus the count, so ascending order lists the most
    // liked (or disliked) first; ties go to fewer of the other kind.
    switch ( Column )
    {
        case 4: return Right("000000" $ (999999 - MapUps(MapIndex)), 6) $ Right("000000" $ MapDowns(MapIndex), 6);
        case 5: return Right("000000" $ (999999 - MapDowns(MapIndex)), 6) $ Right("000000" $ MapUps(MapIndex), 6);
    }
    return Super.SortText(MapIndex, Column);
}

function Free()
{
    Hook = None;
    Super.Free();
}

defaultproperties
{
    ColumnHeadings(0)="Map Name"
    ColumnHeadings(1)="Played"
    ColumnHeadings(2)="Seq"
    ColumnHeadings(3)="Votes"
    ColumnHeadings(4)="Likes"
    ColumnHeadings(5)="Dislikes"
    InitColumnPerc(0)=0.400000
    InitColumnPerc(1)=0.120000
    InitColumnPerc(2)=0.120000
    InitColumnPerc(3)=0.120000
    InitColumnPerc(4)=0.120000
    InitColumnPerc(5)=0.120000
    ColumnHeadingHints(0)="Map Name"
    ColumnHeadingHints(1)="Number of times the map has been played."
    ColumnHeadingHints(2)="Sequence, The number of games that have been played since this map was last played."
    ColumnHeadingHints(3)="Votes for this map as the next map, in this game type."
    ColumnHeadingHints(4)="Players who rated the map Thumbs Up (LIKE or !like)."
    ColumnHeadingHints(5)="Players who rated the map Thumbs Down (DISLIKE or !dislike)."
}
