// The text list in List view: xVoting's map list with a Votes column, so
// List view shows every map's votes as the cards do (the vote tally strip is
// hidden). Click a column heading to sort by it. A subclass can add columns
// by adding headings and extending CellText and SortText.
class SHMapVoteMapList extends MapVoteMultiColumnList;

var int GameConfigIndex; // the game type this list shows; votes count per game type
var SHMapVoteClientHook Hook;

function SHMapVoteClientHook GetHook()
{
    // No Controller (so no PlayerOwner) until the list box shows this list
    if ( Hook == None && Controller != None )
        Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    return Hook;
}

function int GetMyVote(int MapIndex)
{
    local int V;

    if ( GetHook() == None )
        return 0;
    V = Hook.GetMyMapVote(MapIndex);
    if ( V == 0 && VRI != None && MapIndex >= 0 && MapIndex < VRI.MapList.Length
      && VRI.MapList[MapIndex].MapName ~= Hook.CurrentMapName )
        return Hook.MyCurrentMapVote;
    return V;
}

function Free()
{
    Hook = None;
    Super.Free();
}

function LoadList(VotingReplicationInfo LoadVRI, int GameTypeIndex)
{
    GameConfigIndex = GameTypeIndex;
    ApplySavedSort();
    Super.LoadList(LoadVRI, GameTypeIndex);

    // Sort the loaded maps the way a heading click does
    if ( SortData.Length > 0 )
    {
        ChangeSortOrder();
        SortList();
    }
}

// Sort as the player last chose (SHMapVoteClientPrefs, saved by
// OnSortChanged), or by Map Name if this list has no such column.
function ApplySavedSort()
{
    local int Column;
    local SHMapVoteClientPrefs Prefs;

    Prefs = class'SHMapVoteClientPrefs'.static.Get();
    Column = Prefs.ListSortColumn;
    if ( Column >= 0 && Column < ColumnHeadings.Length )
    {
        SortColumn = Column;
        SortDescending = Prefs.bListSortDescending;
    }
    else
    {
        SortColumn = 0;
        SortDescending = False;
    }
    PrevSortColumn = SortColumn;
}

// A map's votes in this list's game type, as xVoting counts them.
function int MapVotes(int MapIndex)
{
    local int i;

    if ( VRI == None )
        return 0;
    for ( i = 0; i < VRI.MapVoteCount.Length; i++ )
    {
        if ( VRI.MapVoteCount[i].MapIndex == MapIndex && VRI.MapVoteCount[i].GameConfigIndex == GameConfigIndex )
            return VRI.MapVoteCount[i].VoteCount;
    }
    return 0;
}

// The text of one cell. Columns: 0 Map Name, 1 Played, 2 Seq, 3 Votes.
function string CellText(int MapIndex, int Column)
{
    switch ( Column )
    {
        case 0: return VRI.MapList[MapIndex].MapName;
        case 1: return string(VRI.MapList[MapIndex].PlayCount);
        case 2: return string(VRI.MapList[MapIndex].Sequence);
        case 3: return string(MapVotes(MapIndex));
    }
    return "";
}

// The sort key of one cell. Votes are stored as 999999 minus the count, so
// ascending order lists the most votes first.
function string SortText(int MapIndex, int Column)
{
    switch ( Column )
    {
        case 0: return Caps(VRI.MapList[MapIndex].MapName);
        case 1: return Right("000000" $ VRI.MapList[MapIndex].PlayCount, 6);
        case 2: return Right("000000" $ VRI.MapList[MapIndex].Sequence, 6);
        case 3: return Right("000000" $ (999999 - MapVotes(MapIndex)), 6);
    }
    return "";
}

// xVoting's DrawItem, drawing every column through CellText.
function DrawItem(Canvas Canvas, int i, float X, float Y, float W, float H, bool bSelected, bool bPending)
{
    local float CellLeft, CellWidth, IconSize;
    local eMenuState MState;
    local GUIStyles DrawStyle;
    local int MapIndex, Column, MyVote;
    local byte OldStyle, IconAlpha;
    local color OldColor;
    local Texture IconTex;

    if ( VRI == None )
        return;

    // Draw the drag-n-drop outline
    if ( bPending && OutlineStyle != None && (bDropSource || bDropTarget) )
    {
        if ( OutlineStyle.Images[MenuState] != None )
        {
            OutlineStyle.Draw(Canvas, MenuState, ClientBounds[0], Y, ClientBounds[2] - ClientBounds[0], ItemHeight);
            if ( DropState == DRP_Source && i != DropIndex )
                OutlineStyle.Draw(Canvas, MenuState, Controller.MouseX - MouseOffset[0], Controller.MouseY - MouseOffset[1] + Y - ClientBounds[1], MouseOffset[2] + MouseOffset[0], ItemHeight);
        }
    }

    // Draw the selection border
    if ( bSelected )
    {
        SelectedStyle.Draw(Canvas, MenuState, X, Y - 2, W, H + 2);
        DrawStyle = SelectedStyle;
    }
    else
        DrawStyle = Style;

    MapIndex = MapVoteData[SortData[i].SortItem];
    if ( !VRI.MapList[MapIndex].bEnabled )
        MState = MSAT_Disabled;
    else
        MState = MenuState;

    for ( Column = 0; Column < ColumnHeadings.Length; Column++ )
    {
        GetCellLeftWidth(Column, CellLeft, CellWidth);
        if ( Column == 0 )
        {
            // Reserve a clean 20px left gutter for personal Liked / Disliked thumb icons
            MyVote = GetMyVote(MapIndex);
            if ( MyVote == 1 || MyVote == -1 )
            {
                OldStyle = Canvas.Style;
                OldColor = Canvas.DrawColor;
                Canvas.Style = 5; // STY_Alpha
                if ( VRI.MapList[MapIndex].bEnabled )
                    IconAlpha = 255;
                else
                    IconAlpha = 150;
                if ( MyVote == 1 )
                {
                    IconTex = Texture'SHMapVote_v4.UI.ThumbUpTex';
                    Canvas.SetDrawColor(74, 222, 128, IconAlpha);
                }
                else
                {
                    IconTex = Texture'SHMapVote_v4.UI.ThumbDownTex';
                    Canvas.SetDrawColor(248, 113, 113, IconAlpha);
                }
                IconSize = FClamp(H - 4.0, 10.0, 15.0);
                Canvas.SetPos(CellLeft + 2.0, Y + (H - IconSize) * 0.5);
                Canvas.DrawTileClipped(IconTex, IconSize, IconSize, 0, 0, IconTex.USize, IconTex.VSize);
                Canvas.Style = OldStyle;
                Canvas.DrawColor = OldColor;
            }
            DrawStyle.DrawText(Canvas, MState, CellLeft + 20.0, Y, FMax(8.0, CellWidth - 20.0), H, TXTA_Left, CellText(MapIndex, Column), FontScale);
        }
        else
            DrawStyle.DrawText(Canvas, MState, CellLeft, Y, CellWidth, H, TXTA_Left, CellText(MapIndex, Column), FontScale);
    }
}

function string GetSortString(int i)
{
    // Equal values in the sort column go by map name. Most maps have no
    // votes, and the sort may not keep equal rows in their old order.
    // The Map Name column uses the name once: name $ name would sort
    // CTF-FaceClassic before CTF-Face.
    if ( SortColumn == 0 )
        return SortText(MapVoteData[i], 0);
    return SortText(MapVoteData[i], SortColumn) $ SortText(MapVoteData[i], 0);
}

event OnSortChanged()
{
    local SHMapVoteClientPrefs Prefs;

    // A newly picked column always starts ascending (for Votes that is the
    // most votes first, see SortText); clicking it again reverses it.
    if ( SortColumn != PrevSortColumn )
        SortDescending = False;
    Super.OnSortChanged();

    // Keep the player's choice for the next time the window opens
    Prefs = class'SHMapVoteClientPrefs'.static.Get();
    Prefs.ListSortColumn = SortColumn;
    Prefs.bListSortDescending = SortDescending;
    Prefs.SaveConfig();
}

defaultproperties
{
    ColumnHeadings(0)="Map Name"
    ColumnHeadings(1)="Played"
    ColumnHeadings(2)="Seq"
    ColumnHeadings(3)="Votes"
    InitColumnPerc(0)=0.520000
    InitColumnPerc(1)=0.160000
    InitColumnPerc(2)=0.160000
    InitColumnPerc(3)=0.160000
    ColumnHeadingHints(0)="Map Name"
    ColumnHeadingHints(1)="Number of times the map has been played."
    ColumnHeadingHints(2)="Sequence, The number of games that have been played since this map was last played."
    ColumnHeadingHints(3)="Votes for this map as the next map, in this game type."
}
