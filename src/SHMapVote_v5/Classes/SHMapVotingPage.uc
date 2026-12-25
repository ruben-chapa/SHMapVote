class SHMapVotingPage extends MapVotingPage;

var automated SHMapRateBar      rb_RateBar;
var automated GUILabel          l_SearchLabel;
var automated SHSearchEditBox   eb_Search;
var automated GUIButton         b_ClearSearch;
var automated GUIButton         b_Sort;
var automated GUIButton         b_Cols;
var automated GUILabel          l_Count;
var automated SHMapCardGrid     g_MapGrid;
var automated GUIVertScrollBar  sb_Grid;
var automated GUILabel          l_SelectedInfo;
var automated GUIButton         b_Filter;
var automated GUIButton         b_View;
var automated SHActiveVotesBar  av_ActiveVotes;

var int CurrentGameConfigIdx;
var int SortMode; // 0=A-Z, 1=Most Played, 2=Least Played, 3=Seq, 4=Votes, 5=Likes
var int RatingFilterMode; // 0=All, 1=Liked, 2=Unrated
var int TotalInGametype;
var int LocalRatingVote;
var int SeenMapVote, SeenGameVote; // Server-recorded vote last shown on the cards
var string CachedCurrentMap;
var bool bUseAutoFocus;
var bool bPendingAutoFocus;
var bool bAspectAdjusted;
var bool bListView;        // Text list instead of picture cards
var bool bListLoaded;
var int ListGameConfigIdx;
var SHMapVoteClientHook RatingsHook; // like/dislike totals; set before sorting
var int SeenRatingsSerial;
var int RateMapIdx;          // map the rate bar rates (see UpdateRateUI); -1 = current map
var string RatePreviewMap;   // map whose preview the rate bar shows
var bool bRatePreviewSet;    // RatePreviewMap's preview was looked up
var int KeepVisibleMap;      // map rated under a rating filter: stays listed until another map is picked; -1 = none

function InitComponent(GUIController MyController, GUIComponent MyOwner)
{
    local SHMapVoteClientPrefs Prefs;

    Super.InitComponent(MyController, MyOwner);

    // Hide legacy center list and background images
    if ( lb_MapListBox != None )
    {
        lb_MapListBox.bVisible = False;
        lb_MapListBox.bAcceptsInput = False;
        lb_MapListBox.SetPosition(0.0, 0.0, 0.001, 0.001, False);
    }
    if ( i_MapListBackground != None )
        i_MapListBackground.bVisible = False;
    if ( i_MapCountListBackground != None )
        i_MapCountListBackground.bVisible = False;

    // Hide xVoting's vote tally strip: its GameType / MapName / Votes columns
    // match neither view, and the vote summary line (UpdateVoteSummary) shows the
    // votes in both. xVoting still fills it, so it stays loaded.
    if ( lb_VoteCountListBox != None )
    {
        lb_VoteCountListBox.SetVisibility(False);
        lb_VoteCountListBox.bAcceptsInput = False;
        lb_VoteCountListBox.SetPosition(0.0, 0.0, 0.001, 0.001, False);
    }

    // Toolbar gametype dropdown (final X/Width set by ApplyViewLayout / defaultproperties)
    if ( co_GameType != None )
    {
        co_GameType.SetCaption("Mode:");
        co_GameType.WinLeft = 0.020000;
        co_GameType.WinTop = 0.157000;
        co_GameType.WinWidth = 0.255000;
        co_GameType.WinHeight = 0.034000;
        co_GameType.CaptionWidth = 0.230000;
        co_GameType.bBoundToParent = True;
        co_GameType.bScaleToParent = True;
    }

    // Compact Chat & Vote footer at bottom
    if ( f_Chat != None )
    {
        f_Chat.WinLeft = 0.020000;
        f_Chat.WinTop = 0.818000;
        f_Chat.WinWidth = 0.960000;
        f_Chat.WinHeight = 0.162000;
        f_Chat.bBoundToParent = True;
        f_Chat.bScaleToParent = True;
    }

    // Hook active votes bar + grid + scrollbar + search + rating bar delegates
    av_ActiveVotes.OnChipSelected = HandleActiveVoteSelected;
    av_ActiveVotes.OnChipDoubleClicked = HandleActiveVoteDoubleClicked;
    av_ActiveVotes.OnMoreClicked = HandleActiveVotesMoreClicked;
    rb_RateBar.OnRateSelected = SubmitRate;
    g_MapGrid.MyScrollBar = sb_Grid;
    g_MapGrid.OnSelectionChanged = HandleGridSelectionChanged;
    g_MapGrid.OnCardDoubleClicked = HandleCardDoubleClicked;
    sb_Grid.PositionChanged = HandleScrollBarChanged;

    eb_Search.OnChange = SearchTextChanged;
    eb_Search.OnEscapePressed = HandleSearchEscape;
    eb_Search.OnEnterPressed = HandleSearchEnter;
    eb_Search.OnWheelScroll = HandleSearchWheel;

    b_ClearSearch.OnClick = ClearSearchClicked;
    b_Filter.OnClick = FilterButtonClicked;
    b_Sort.OnClick = SortButtonClicked;
    b_Cols.OnClick = ColsButtonClicked;
    b_View.OnClick = ViewButtonClicked;

    Prefs = class'SHMapVoteClientPrefs'.static.Get();
    bListView = Prefs.bListView;
    ApplyViewLayout();

    // The player's last Cards sort (List view's sort is kept by the list);
    // Sort: Likes only while the server shows the totals
    SortMode = Prefs.CardSortMode;
    if ( SortMode < 0 || SortMode > 5 || (SortMode == 5 && !ShowRatingTotals()) )
        SortMode = 0;
    UpdateFilterCaption();
    UpdateSortCaption();
    UpdateColsCaption();
    UpdateRateUI();
}

function AdjustWindowAspect()
{
    local float Aspect, TargetW;

    if ( bAspectAdjusted || Controller == None || Controller.ResY <= 0 )
        return;

    bAspectAdjusted = True;
    Aspect = float(Controller.ResX) / float(Controller.ResY);

    if ( Aspect > 1.85 )
    {
        TargetW = FClamp((0.940000 * float(Controller.ResY) * 1.777778) / float(Controller.ResX), 0.380000, 0.880000);
        WinWidth = TargetW;
        WinLeft = (1.0 - TargetW) * 0.5;
        WinTop = 0.030000;
        WinHeight = 0.940000;
        DefaultLeft = WinLeft;
        DefaultTop = WinTop;
        DefaultWidth = WinWidth;
        DefaultHeight = WinHeight;
        SetPosition(WinLeft, WinTop, WinWidth, WinHeight, False);
    }
}

function array< class<SHMapPreviewPack> > LoadPreviewPacks()
{
    local array< class<SHMapPreviewPack> > Result;
    local array<string> Names;
    local string CSV;
    local int i;
    local class<SHMapPreviewPack> PackClass;
    local SHMapVoteClientHook Hook;

    bUseAutoFocus = True;
    g_MapGrid.NumCols = 3;
    LocalRatingVote = 0;
    CachedCurrentMap = "";

    Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    if ( Hook != None )
    {
        CSV = Hook.PackListCSV;
        if ( Hook.DefaultColumns == 3 || Hook.DefaultColumns == 4 )
            g_MapGrid.NumCols = Hook.DefaultColumns;
        bUseAutoFocus = Hook.bAutoFocusSearch;
        LocalRatingVote = Hook.MyCurrentMapVote;
        CachedCurrentMap = Hook.CurrentMapName;
    }

    if ( CSV == "" )
        CSV = "SHMapPack_Bow_v2.BowPreviewPack";

    Split(CSV, ",", Names);
    for ( i = 0; i < Names.Length; i++ )
    {
        if ( Names[i] == "" )
            continue;
        PackClass = class<SHMapPreviewPack>(DynamicLoadObject(Names[i], class'Class', True));
        if ( PackClass != None )
            Result[Result.Length] = PackClass;
    }
    return Result;
}

function InternalOnOpen()
{
    local int i, d;
    local array< class<SHMapPreviewPack> > Packs;

    AdjustWindowAspect();

    if ( MVRI == None || !MVRI.bMapVote )
    {
        Controller.OpenMenu("GUI2K4.GUI2K4QuestionPage");
        GUIQuestionPage(Controller.TopPage()).SetupQuestion(lmsgMapVotingDisabled, QBTN_Ok, QBTN_Ok);
        GUIQuestionPage(Controller.TopPage()).OnButtonClick = OnOkButtonClick;
        return;
    }

    if ( MVRI.GameConfig.Length < MVRI.GameConfigCount || MVRI.MapList.Length < MVRI.MapCount )
    {
        Controller.OpenMenu("GUI2K4.GUI2K4QuestionPage");
        GUIQuestionPage(Controller.TopPage()).SetupQuestion(lmsgReplicationNotFinished, QBTN_Ok, QBTN_Ok);
        GUIQuestionPage(Controller.TopPage()).OnButtonClick = OnOkButtonClick;
        return;
    }

    co_GameType.OnChange = None;
    co_GameType.MyComboBox.List.Clear();
    for ( i = 0; i < MVRI.GameConfig.Length; i++ )
        co_GameType.AddItem(MVRI.GameConfig[i].GameName, None, string(i));
    co_GameType.MyComboBox.List.SortList();

    t_WindowTitle.Caption = WindowName @ "(" $ lmsgMode[MVRI.Mode] $ ")";

    MapVoteCountMultiColumnList(lb_VoteCountListBox.List).LoadList(MVRI);
    lb_VoteCountListBox.List.OnDblClick = MapListDblClick;
    bListLoaded = False;
    lb_VoteCountListBox.List.bDropTarget = True;

    co_GameType.OnChange = GameTypeChanged;
    f_Chat.OnSubmit = Submit;

    Packs = LoadPreviewPacks();
    g_MapGrid.SetPreviewSource(MVRI, Packs);
    bRatePreviewSet = False; // new previews: look the rate bar's up again
    UpdateColsCaption();
    UpdateRateUI();
    SeenMapVote = -2;
    SeenGameVote = -2;
    SyncServerVote(class'SHMapVoteClientHook'.static.FindHook(PlayerOwner()));
    if ( RatingsHook != None )
        SeenRatingsSerial = RatingsHook.RatingsSerial;
    else if ( class'SHMapVoteClientHook'.static.FindHook(PlayerOwner()) != None )
        SeenRatingsSerial = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner()).RatingsSerial;

    d = co_GameType.MyComboBox.List.FindExtra(string(MVRI.CurrentGameConfig));
    if ( d > -1 )
        co_GameType.SetIndex(d);
    else if ( co_GameType.ItemCount() > 0 )
        co_GameType.SetIndex(0);

    CurrentGameConfigIdx = int(co_GameType.GetExtra());
    ApplyFilterAndSort();

    if ( bUseAutoFocus )
        bPendingAutoFocus = True;
    SetTimer(0.20, True);
}

event Timer()
{
    local SHMapVoteClientHook Hook;

    if ( bPendingAutoFocus )
    {
        bPendingAutoFocus = False;
        if ( Controller != None && Controller.ActivePage == Self && eb_Search != None )
        {
            if ( f_Chat == None || f_Chat.ed_Chat == None || Controller.FocusedControl != f_Chat.ed_Chat.MyEditBox )
                eb_Search.SetFocus(None);
        }
        SetTimer(0.50, True);
    }

    Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    if ( Hook != None && (Hook.MyCurrentMapVote != LocalRatingVote || Hook.CurrentMapName != CachedCurrentMap) )
    {
        LocalRatingVote = Hook.MyCurrentMapVote;
        CachedCurrentMap = Hook.CurrentMapName;
        UpdateRateUI();
    }
    SyncServerVote(Hook);
    if ( Hook != None && g_MapGrid.RatingsHook != Hook )
        g_MapGrid.RatingsHook = Hook; // the cards draw the counts
    if ( Hook != None && Hook.RatingsSerial != SeenRatingsSerial )
    {
        SeenRatingsSerial = Hook.RatingsSerial;
        RatingsHook = Hook;
        RatingsChanged();
    }
}

// Mark the card the server has recorded as this player's vote. The window is
// created again each time it opens, so this restores the mark after reopening,
// and a vote the server refused never gets marked.
function SyncServerVote(SHMapVoteClientHook Hook)
{
    if ( Hook == None )
        return;
    if ( Hook.MyMapVote == SeenMapVote && Hook.MyGameVote == SeenGameVote )
        return;

    SeenMapVote = Hook.MyMapVote;
    SeenGameVote = Hook.MyGameVote;
    g_MapGrid.SetLocalVote(SeenMapVote, SeenGameVote);
    if ( av_ActiveVotes != None )
        av_ActiveVotes.SetLocalVote(SeenMapVote, SeenGameVote);
}

// New like/dislike totals or personal ratings arrived. Re-filter/re-sort only
// when the active view depends on them, preserving scroll position.
function RatingsChanged()
{
    if ( !bListView && (SortMode == 5 || RatingFilterMode != 0) )
    {
        ApplyFilterAndSort(True);
        return;
    }
    if ( bListView && RatingFilterMode != 0 )
    {
        ApplyFilterAndSort(True);
        return;
    }
    if ( bListView && lb_MapListBox != None && lb_MapListBox.List != None
        && lb_MapListBox.List.SortColumn >= 4 )
        ResortTextList(); // sorted by Likes or Dislikes
    UpdateSelectedInfo(GetSelectedMap());
    UpdateRateUI(); // this player's own rating of the selected map may have changed
}

function int GetMyMapRating(SHMapVoteClientHook Hook, int MapIdx)
{
    local int V;

    if ( Hook == None )
        return 0;
    V = Hook.GetMyMapVote(MapIdx);
    if ( V == 0 && MVRI != None && MapIdx >= 0 && MapIdx < MVRI.MapList.Length
      && MVRI.MapList[MapIdx].MapName ~= Hook.CurrentMapName )
        return Hook.MyCurrentMapVote;
    return V;
}

// Players see like/dislike totals only if the server admin turned on
// MutSHMapVote.bShowRatingTotals; by default ratings stay hidden.
function bool ShowRatingTotals()
{
    local SHMapVoteClientHook Hook;

    Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    return Hook != None && Hook.bShowRatingTotals;
}

function int MapLikes(int MapIndex)
{
    if ( RatingsHook != None )
        return RatingsHook.GetMapUps(MapIndex);
    return 0;
}

function int MapDislikes(int MapIndex)
{
    if ( RatingsHook != None )
        return RatingsHook.GetMapDowns(MapIndex);
    return 0;
}

// The map the rate bar rates: the map selected in the window, or -1 for the
// current map (nothing selected, or the current map is the one selected).
function int GetRateMapIndex(SHMapVoteClientHook Hook)
{
    local int MapIdx;
    local string CurMap;

    if ( Hook == None || MVRI == None )
        return -1;

    MapIdx = GetSelectedMap();
    if ( MapIdx < 0 || MapIdx >= MVRI.MapList.Length )
        return -1;

    CurMap = Hook.CurrentMapName;
    if ( CurMap == "" && PlayerOwner() != None )
        CurMap = PlayerOwner().GetURLMap(False);
    if ( MVRI.MapList[MapIdx].MapName ~= CurMap )
        return -1;
    return MapIdx;
}

// Point the rate bar at the selected map, or at the current map when none is
// selected, with this player's own rating of it. Call it when the selection
// or this player's ratings change.
function UpdateRateUI()
{
    local string LabelMap;
    local Texture PrevTex;
    local int PU, PV, PUL, PVL, VoteVal;
    local SHMapVoteClientHook Hook;

    Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    RateMapIdx = GetRateMapIndex(Hook);
    if ( RateMapIdx >= 0 )
    {
        LabelMap = MVRI.MapList[RateMapIdx].MapName;
        VoteVal = Hook.GetMyMapVote(RateMapIdx);
    }
    else
    {
        LabelMap = CachedCurrentMap;
        if ( LabelMap == "" && PlayerOwner() != None )
            LabelMap = PlayerOwner().GetURLMap(False);
        VoteVal = LocalRatingVote;
    }

    rb_RateBar.SetMapInfo(LabelMap, VoteVal, RateMapIdx >= 0);

    // The preview lookup walks the whole map list: redo it only for another map
    if ( bRatePreviewSet && LabelMap == RatePreviewMap )
        return;
    RatePreviewMap = LabelMap;
    bRatePreviewSet = True;
    if ( LabelMap != "" && g_MapGrid != None && g_MapGrid.GetPreviewForMapName(LabelMap, PrevTex, PU, PV, PUL, PVL) )
        rb_RateBar.SetMapPreview(PrevTex, PU, PV, PUL, PVL);
    else
        rb_RateBar.SetMapPreview(None, 0, 0, 0, 0);
}

// LIKE or DISLIKE clicked: rate the map the bar shows (UpdateRateUI picked it).
function SubmitRate(int VoteVal)
{
    local SHMapVoteClientHook Hook;
    local int i;
    local string CurMap;

    Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    if ( Hook == None )
        return;

    if ( RateMapIdx >= 0 && MVRI != None && RateMapIdx < MVRI.MapList.Length )
    {
        Hook.ServerRateMap(RateMapIdx, VoteVal);
        Hook.SetMyMapVote(RateMapIdx, VoteVal); // light the button now; the server confirms
    }
    else
    {
        Hook.ServerRateCurrentMap(VoteVal);
        LocalRatingVote = VoteVal;
        Hook.MyCurrentMapVote = VoteVal;
        CurMap = Hook.CurrentMapName;
        if ( CurMap == "" && PlayerOwner() != None )
            CurMap = PlayerOwner().GetURLMap(False);
        if ( CurMap != "" && MVRI != None )
        {
            for ( i = 0; i < MVRI.MapList.Length; i++ )
            {
                if ( MVRI.MapList[i].MapName ~= CurMap )
                {
                    Hook.SetMyMapVote(i, VoteVal);
                    break;
                }
            }
        }
    }
    if ( RatingFilterMode != 0 )
    {
        // The filter may now hide the rated map. Keep it listed and selected,
        // or the next LIKE/DISLIKE click would rate the current map instead.
        KeepVisibleMap = GetSelectedMap();
        ApplyFilterAndSort(True);
    }
    else
        UpdateRateUI();
}

function bool AlignBK(Canvas C)
{
    return False;
}

function GameTypeChanged(GUIComponent Sender)
{
    local int GameTypeIndex;

    GameTypeIndex = int(co_GameType.GetExtra());
    if ( GameTypeIndex > -1 )
    {
        CurrentGameConfigIdx = GameTypeIndex;
        KeepVisibleMap = -1;
        ApplyFilterAndSort();
    }
}

function SearchTextChanged(GUIComponent Sender)
{
    KeepVisibleMap = -1;
    ApplyFilterAndSort();
}

function HandleSearchEscape()
{
    if ( eb_Search.GetText() != "" )
    {
        eb_Search.SetText("");
        ApplyFilterAndSort();
    }
    else
    {
        Controller.CloseMenu(False);
    }
}

function HandleSearchEnter()
{
    local int MapIndex;

    if ( bListView )
    {
        if ( GetListSelectedMap() < 0 && lb_MapListBox.List != None && lb_MapListBox.List.ItemCount > 0 )
            lb_MapListBox.List.SetIndex(0);
        SendVote(None);
        return;
    }

    MapIndex = g_MapGrid.GetSelectedMapIndex();
    if ( MapIndex < 0 && g_MapGrid.VisibleMaps.Length > 0 )
    {
        g_MapGrid.SelectedPos = 0;
        HandleGridSelectionChanged(g_MapGrid.VisibleMaps[0]);
    }
    SendVote(None);
}

function HandleSearchWheel(int Delta)
{
    if ( bListView )
    {
        if ( lb_MapListBox != None && lb_MapListBox.List != None )
        {
            if ( Delta < 0 )
                lb_MapListBox.List.WheelUp();
            else if ( Delta > 0 )
                lb_MapListBox.List.WheelDown();
        }
    }
    else
        g_MapGrid.ScrollRows(Delta);
}

function bool ClearSearchClicked(GUIComponent Sender)
{
    eb_Search.SetText("");
    ApplyFilterAndSort();
    eb_Search.SetFocus(None);
    return True;
}

function bool FilterButtonClicked(GUIComponent Sender)
{
    RatingFilterMode = (RatingFilterMode + 1) % 3;
    KeepVisibleMap = -1;
    UpdateFilterCaption();
    ApplyFilterAndSort();
    return True;
}

function UpdateFilterCaption()
{
    if ( b_Filter == None )
        return;
    switch ( RatingFilterMode )
    {
        case 0:
            b_Filter.Caption = "Filter: All";
            b_Filter.SetHint("Show all maps (click to filter to maps you liked)");
            break;
        case 1:
            b_Filter.Caption = "Filter: Liked";
            b_Filter.SetHint("Showing only maps you liked (click to show unrated maps)");
            break;
        case 2:
            b_Filter.Caption = "Filter: Unrated";
            b_Filter.SetHint("Showing only maps you haven't rated yet (click to show all)");
            break;
    }
}

function bool SortButtonClicked(GUIComponent Sender)
{
    local SHMapVoteClientPrefs Prefs;

    SortMode = (SortMode + 1) % 6;
    if ( SortMode == 5 && !ShowRatingTotals() )
        SortMode = 0; // no Sort: Likes without the totals
    Prefs = class'SHMapVoteClientPrefs'.static.Get();
    Prefs.CardSortMode = SortMode;
    Prefs.SaveConfig();
    UpdateSortCaption();
    ApplyFilterAndSort();
    return True;
}

function bool ColsButtonClicked(GUIComponent Sender)
{
    if ( g_MapGrid.NumCols == 3 )
        g_MapGrid.SetColumns(4);
    else
        g_MapGrid.SetColumns(3);
    UpdateColsCaption();
    return True;
}

function bool ViewButtonClicked(GUIComponent Sender)
{
    local int MapIndex;
    local SHMapVoteClientPrefs Prefs;

    // Carry the map picked in the view being left over to the new one:
    // ApplyFilterAndSort keeps the grid's selection and SyncTextList selects
    // the same map in the list.
    MapIndex = GetSelectedMap();
    bListView = !bListView;
    Prefs = class'SHMapVoteClientPrefs'.static.Get();
    Prefs.bListView = bListView;
    Prefs.SaveConfig();
    ApplyViewLayout();
    g_MapGrid.SetSelectedMapIndex(MapIndex);
    ApplyFilterAndSort();
    return True;
}

// Both views show the interactive active votes bar at the top in place of
// xVoting's stock vote tally strip. Cards view shows the card grid; List view
// brings back the text list.
function ApplyViewLayout()
{
    local float BarTop, ToolTop, ListTop, ListHeight;

    BarTop = 0.091000; // below the interactive active votes bar
    ToolTop = BarTop + 0.066000;
    ListTop = BarTop + 0.106000;
    ListHeight = 0.780000 - ListTop;

    av_ActiveVotes.WinTop = 0.044000;
    av_ActiveVotes.WinHeight = 0.042000;
    rb_RateBar.WinTop = BarTop;
    rb_RateBar.WinHeight = 0.060000;
    if ( co_GameType != None )
        co_GameType.WinTop = ToolTop;
    l_SearchLabel.WinTop = ToolTop;
    eb_Search.WinTop = ToolTop;
    b_ClearSearch.WinTop = ToolTop;
    b_Filter.WinTop = ToolTop;
    b_View.WinTop = ToolTop;
    b_Sort.WinTop = ToolTop;
    b_Cols.WinTop = ToolTop;
    l_Count.WinTop = ToolTop;

    // The text list sorts by clicking its column headers and has no columns setting.
    b_Sort.SetVisibility(!bListView);
    b_Cols.SetVisibility(!bListView);

    g_MapGrid.WinTop = ListTop;
    g_MapGrid.WinHeight = ListHeight;
    g_MapGrid.SetVisibility(!bListView);
    g_MapGrid.bAcceptsInput = !bListView;
    sb_Grid.WinTop = ListTop;
    sb_Grid.WinHeight = ListHeight;
    sb_Grid.SetVisibility(!bListView);

    if ( lb_MapListBox != None )
    {
        lb_MapListBox.WinLeft = 0.020000;
        lb_MapListBox.WinTop = ListTop;
        lb_MapListBox.WinWidth = 0.960000;
        lb_MapListBox.WinHeight = ListHeight;
        lb_MapListBox.bBoundToParent = True;
        lb_MapListBox.bScaleToParent = True;
        lb_MapListBox.SetVisibility(bListView);
        lb_MapListBox.bAcceptsInput = bListView;
    }

    if ( bListView )
    {
        b_View.Caption = "Cards";
        b_View.SetHint("Show map pictures");
    }
    else
    {
        b_View.Caption = "List";
        b_View.SetHint("Show a text list of maps");
    }
}

// Fill the stock text list from the maps the cards would show, so the search
// box and the game type filter work the same way in List view, then select
// the grid's selected map again (the grid keeps it for both views, see
// HandleListChange).
function SyncTextList()
{
    local MapVoteMultiColumnList L;
    local int i, Row, KeepMap;

    if ( !bListView || MVRI == None || lb_MapListBox == None
        || CurrentGameConfigIdx < 0 || CurrentGameConfigIdx >= MVRI.GameConfig.Length )
        return;

    if ( !bListLoaded )
    {
        lb_MapListBox.LoadList(MVRI);
        bListLoaded = True;
        ListGameConfigIdx = -1;
    }
    if ( ListGameConfigIdx != CurrentGameConfigIdx )
    {
        lb_MapListBox.ChangeGameType(CurrentGameConfigIdx);
        ListGameConfigIdx = CurrentGameConfigIdx;
        // Each game type has its own list: sort this one as the player last chose
        if ( SHMapVoteMapList(lb_MapListBox.List) != None )
            SHMapVoteMapList(lb_MapListBox.List).ApplySavedSort();
    }

    L = MapVoteMultiColumnList(lb_MapListBox.List);
    if ( L == None )
        return;
    L.OnDblClick = MapListDblClick;
    L.OnChange = HandleListChange;

    // Read it first: Clear() deselects, and HandleListChange copies that to the grid.
    KeepMap = g_MapGrid.GetSelectedMapIndex();
    L.Clear();
    for ( i = 0; i < g_MapGrid.VisibleMaps.Length; i++ )
    {
        L.MapVoteData[L.MapVoteData.Length] = g_MapGrid.VisibleMaps[i];
        L.AddedItem();
    }

    if ( KeepMap < 0 )
        return;

    // The list would sort itself before it is next drawn; sort it now so the
    // rows are final, then find the row that shows KeepMap the same way
    // GetSelectedMapIndex reads a row (SortData[Row].SortItem -> MapVoteData).
    L.SortList();
    for ( Row = 0; Row < L.SortData.Length; Row++ )
    {
        if ( L.MapVoteData[L.SortData[Row].SortItem] == KeepMap )
        {
            L.SetIndex(Row);
            break;
        }
    }
}

// ApplyFilterAndSort keeps the selection through the grid in both views, so
// copy the list's choice there too.
function HandleListChange(GUIComponent Sender)
{
    g_MapGrid.SetSelectedMapIndex(GetListSelectedMap());
    UpdateSelectedInfo(GetListSelectedMap());
    UpdateRateUI();
}

function int GetListSelectedMap()
{
    local MapVoteMultiColumnList L;

    if ( lb_MapListBox == None )
        return -1;
    L = MapVoteMultiColumnList(lb_MapListBox.List);
    if ( L == None || L.Index < 0 || L.Index >= L.ItemCount )
        return -1;
    return L.GetSelectedMapIndex();
}

function int GetSelectedMap()
{
    if ( bListView )
        return GetListSelectedMap();
    return g_MapGrid.GetSelectedMapIndex();
}

function UpdateSortCaption()
{
    switch ( SortMode )
    {
        case 0: b_Sort.Caption = "Sort: A-Z"; break;
        case 1: b_Sort.Caption = "Sort: Played"; break;
        case 2: b_Sort.Caption = "Sort: Least"; break;
        case 3: b_Sort.Caption = "Sort: Seq"; break;
        case 4: b_Sort.Caption = "Sort: Votes"; break;
        case 5: b_Sort.Caption = "Sort: Likes"; break;
    }
}

function UpdateColsCaption()
{
    b_Cols.Caption = string(g_MapGrid.NumCols) $ " Col";
}

function HandleScrollBarChanged(int NewPos)
{
    g_MapGrid.SetTopRow(NewPos);
}

// A single click only selects (and so points the rate bar at the map); voting
// takes a double-click or Enter (HandleCardDoubleClicked).
function HandleGridSelectionChanged(int MapIndex)
{
    // Another map picked: the map kept listed after rating it may go now. -1 is
    // not a pick (SyncTextList clears the list before it selects the map again).
    if ( MapIndex >= 0 && MapIndex != KeepVisibleMap )
        KeepVisibleMap = -1;
    UpdateSelectedInfo(MapIndex);
    UpdateRateUI();
}

function HandleCardDoubleClicked(int MapIndex)
{
    SendVote(None);
}

function UpdateSelectedInfo(int MapIndex)
{
    local string S;

    if ( MVRI == None || MapIndex < 0 || MapIndex >= MVRI.MapList.Length )
    {
        if ( bListView )
            l_SelectedInfo.Caption = "Click a map to select and rate it; double-click (or Enter/Submit) to vote for it";
        else
            l_SelectedInfo.Caption = "Click a map card to select and rate it; double-click (or Enter/Submit) to vote for it";
        return;
    }

    S = MVRI.MapList[MapIndex].MapName
      $ "   |   Played: " $ string(MVRI.MapList[MapIndex].PlayCount)
      $ "   |   Seq: " $ string(MVRI.MapList[MapIndex].Sequence)
      $ "   |   Votes: " $ string(g_MapGrid.GetMapVotes(MapIndex));
    if ( ShowRatingTotals() )
        S $= "   |   Likes: " $ string(MapLikes(MapIndex))
          $ "   |   Dislikes: " $ string(MapDislikes(MapIndex));
    if ( !MVRI.MapList[MapIndex].bEnabled )
        S $= "   [COOLDOWN]";
    l_SelectedInfo.Caption = S;
}

function int CompareMaps(int A, int B)
{
    local int VA, VB;

    if ( A == B )
        return 0;

    switch ( SortMode )
    {
        case 1: // Most Played
            if ( MVRI.MapList[A].PlayCount != MVRI.MapList[B].PlayCount )
            {
                if ( MVRI.MapList[A].PlayCount > MVRI.MapList[B].PlayCount )
                    return -1;
                return 1;
            }
            break;

        case 2: // Least Played
            if ( MVRI.MapList[A].PlayCount != MVRI.MapList[B].PlayCount )
            {
                if ( MVRI.MapList[A].PlayCount < MVRI.MapList[B].PlayCount )
                    return -1;
                return 1;
            }
            break;

        case 3: // Sequence desc
            if ( MVRI.MapList[A].Sequence != MVRI.MapList[B].Sequence )
            {
                if ( MVRI.MapList[A].Sequence > MVRI.MapList[B].Sequence )
                    return -1;
                return 1;
            }
            break;

        case 4: // Votes desc
            VA = g_MapGrid.GetMapVotes(A);
            VB = g_MapGrid.GetMapVotes(B);
            if ( VA != VB )
            {
                if ( VA > VB )
                    return -1;
                return 1;
            }
            break;

        case 5: // Likes desc, then fewer dislikes first
            VA = MapLikes(A);
            VB = MapLikes(B);
            if ( VA == VB )
            {
                VA = MapDislikes(B);
                VB = MapDislikes(A);
            }
            if ( VA != VB )
            {
                if ( VA > VB )
                    return -1;
                return 1;
            }
            break;
    }

    if ( Caps(MVRI.MapList[A].MapName) < Caps(MVRI.MapList[B].MapName) )
        return -1;
    if ( Caps(MVRI.MapList[A].MapName) > Caps(MVRI.MapList[B].MapName) )
        return 1;
    return 0;
}

function SortVisibleMaps()
{
    local array<int> StackL, StackR;
    local int Low, High, i, j, Pivot, Tmp;

    if ( g_MapGrid.VisibleMaps.Length <= 1 )
        return;

    StackL[0] = 0;
    StackR[0] = g_MapGrid.VisibleMaps.Length - 1;

    while ( StackL.Length > 0 )
    {
        Low = StackL[StackL.Length - 1];
        High = StackR[StackR.Length - 1];
        StackL.Remove(StackL.Length - 1, 1);
        StackR.Remove(StackR.Length - 1, 1);

        if ( Low >= High )
            continue;

        Pivot = g_MapGrid.VisibleMaps[(Low + High) / 2];
        i = Low;
        j = High;

        while ( i <= j )
        {
            while ( CompareMaps(g_MapGrid.VisibleMaps[i], Pivot) < 0 )
                i++;
            while ( CompareMaps(g_MapGrid.VisibleMaps[j], Pivot) > 0 )
                j--;
            if ( i <= j )
            {
                Tmp = g_MapGrid.VisibleMaps[i];
                g_MapGrid.VisibleMaps[i] = g_MapGrid.VisibleMaps[j];
                g_MapGrid.VisibleMaps[j] = Tmp;
                i++;
                j--;
            }
        }

        if ( Low < j )
        {
            StackL[StackL.Length] = Low;
            StackR[StackR.Length] = j;
        }
        if ( i < High )
        {
            StackL[StackL.Length] = i;
            StackR[StackR.Length] = High;
        }
    }
}

function ApplyFilterAndSort(optional bool bKeepScroll)
{
    local int m, p, PrevSelectedMap, KeepGridTop, KeepListTop;
    local array<string> PrefixList;
    local string Query, MapUpper;
    local bool bMatchPrefix;

    if ( MVRI == None )
        return;

    KeepGridTop = g_MapGrid.TopRow;
    KeepListTop = 0;
    if ( bListView && lb_MapListBox != None && lb_MapListBox.List != None )
        KeepListTop = lb_MapListBox.List.Top;

    PrevSelectedMap = g_MapGrid.GetSelectedMapIndex();
    RatingsHook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    g_MapGrid.RatingsHook = RatingsHook;
    g_MapGrid.RefreshVoteCounts(CurrentGameConfigIdx);
    g_MapGrid.VisibleMaps.Length = 0;
    TotalInGametype = 0;

    if ( CurrentGameConfigIdx >= 0 && CurrentGameConfigIdx < MVRI.GameConfig.Length )
        Split(MVRI.GameConfig[CurrentGameConfigIdx].Prefix, ",", PrefixList);

    Query = Caps(eb_Search.GetText());

    for ( m = 0; m < MVRI.MapList.Length; m++ )
    {
        bMatchPrefix = (PrefixList.Length == 0);
        for ( p = 0; p < PrefixList.Length; p++ )
        {
            if ( PrefixList[p] != "" && Left(MVRI.MapList[m].MapName, Len(PrefixList[p])) ~= PrefixList[p] )
            {
                bMatchPrefix = True;
                break;
            }
        }

        if ( !bMatchPrefix )
            continue;

        TotalInGametype++;
        if ( Query != "" )
        {
            MapUpper = Caps(MVRI.MapList[m].MapName);
            if ( InStr(MapUpper, Query) == -1 )
                continue;
        }

        // The map just rated stays listed (see SubmitRate)
        if ( m != KeepVisibleMap )
        {
            if ( RatingFilterMode == 1 && GetMyMapRating(RatingsHook, m) != 1 )
                continue;
            if ( RatingFilterMode == 2 && GetMyMapRating(RatingsHook, m) != 0 )
                continue;
        }

        g_MapGrid.VisibleMaps[g_MapGrid.VisibleMaps.Length] = m;
    }

    SortVisibleMaps();
    if ( bKeepScroll )
    {
        g_MapGrid.SetTopRow(KeepGridTop);
        g_MapGrid.SetSelectedMapIndex(PrevSelectedMap);
        SyncTextList();
        if ( bListView && lb_MapListBox != None && lb_MapListBox.List != None )
            lb_MapListBox.List.SetTopItem(KeepListTop);
    }
    else
    {
        g_MapGrid.TopRow = 0;
        g_MapGrid.SetSelectedMapIndex(PrevSelectedMap);
        g_MapGrid.SyncScrollBar();
        SyncTextList();
    }

    l_Count.Caption = string(g_MapGrid.VisibleMaps.Length) $ "/" $ string(TotalInGametype) $ " maps";
    UpdateVoteSummary();
    UpdateSelectedInfo(GetSelectedMap());
    UpdateRateUI(); // the selection may have changed (filtered out, or a view switch)
}

// Keep the interactive active votes bar synced with xVoting's live vote counts
function UpdateVoteSummary()
{
    if ( av_ActiveVotes == None )
        return;
    av_ActiveVotes.SetVoteSource(MVRI, CurrentGameConfigIdx);
    av_ActiveVotes.SetLocalVote(SeenMapVote, SeenGameVote);
}

function HandleActiveVoteSelected(int MapIdx, int GameIdx)
{
    local int ComboIdx;
    local bool bNeedsRefilter;

    if ( MVRI == None || MapIdx < 0 || MapIdx >= MVRI.MapList.Length )
        return;

    if ( GameIdx != CurrentGameConfigIdx && GameIdx >= 0 && GameIdx < MVRI.GameConfig.Length )
    {
        ComboIdx = co_GameType.MyComboBox.List.FindExtra(string(GameIdx));
        if ( ComboIdx >= 0 )
        {
            co_GameType.SetIndex(ComboIdx);
            CurrentGameConfigIdx = GameIdx;
            KeepVisibleMap = -1;
            bNeedsRefilter = True;
        }
    }

    if ( bNeedsRefilter )
        ApplyFilterAndSort();

    g_MapGrid.SetSelectedMapIndex(MapIdx);
    if ( g_MapGrid.GetSelectedMapIndex() != MapIdx && (eb_Search.GetText() != "" || RatingFilterMode != 0) )
    {
        eb_Search.SetText("");
        RatingFilterMode = 0;
        UpdateFilterCaption();
        ApplyFilterAndSort();
        g_MapGrid.SetSelectedMapIndex(MapIdx);
    }

    if ( bListView )
        SyncTextList();
    else
        g_MapGrid.EnsureSelectedVisible(); // scroll to the card
    UpdateSelectedInfo(MapIdx);
    UpdateRateUI();
}

function HandleActiveVoteDoubleClicked(int MapIdx, int GameIdx)
{
    SendMapVoteFor(MapIdx, GameIdx);
}

function HandleActiveVotesMoreClicked()
{
    local MapVoteMultiColumnList L;

    // Sort by Votes temporarily without overwriting the player's saved User.ini sort.
    if ( bListView )
    {
        if ( lb_MapListBox != None && lb_MapListBox.List != None )
        {
            L = MapVoteMultiColumnList(lb_MapListBox.List);
            if ( L != None )
            {
                L.SortColumn = 3;
                L.SortDescending = False;
                if ( SHMapVoteMapList(L) != None )
                    SHMapVoteMapList(L).PrevSortColumn = 3;
                SyncTextList();
                L.SetTopItem(0);
            }
        }
    }
    else
    {
        SortMode = 4;
        UpdateSortCaption();
        ApplyFilterAndSort();
    }
}

function UpdateMapVoteCount(int UpdatedIndex, bool bRemoved)
{
    Super.UpdateMapVoteCount(UpdatedIndex, bRemoved);
    g_MapGrid.RefreshVoteCounts(CurrentGameConfigIdx);
    SyncServerVote(class'SHMapVoteClientHook'.static.FindHook(PlayerOwner()));
    UpdateVoteSummary();
    if ( SortMode == 4 && !bListView )
        ApplyFilterAndSort(True);
    else
    {
        if ( bListView && lb_MapListBox != None && lb_MapListBox.List != None
            && lb_MapListBox.List.SortColumn == 3 )
            ResortTextList(); // sorted by Votes
        UpdateSelectedInfo(GetSelectedMap());
    }
}

// The text list sorts only when it is refilled. Refill it (SyncTextList keeps
// the selected map) and keep the scroll position, so the list doesn't jump
// while someone browses it.
function ResortTextList()
{
    local MapVoteMultiColumnList L;
    local int KeepTop;

    if ( lb_MapListBox == None )
        return;
    L = MapVoteMultiColumnList(lb_MapListBox.List);
    if ( L == None )
        return;
    KeepTop = L.Top;
    SyncTextList();
    L.SetTopItem(KeepTop);
}

function Free()
{
    RatingsHook = None;
    if ( g_MapGrid != None )
        g_MapGrid.RatingsHook = None;
    Super.Free();
}

function SendMapVoteFor(int MapIndex, int GameConfigIndex)
{
    local PlayerReplicationInfo PRI;

    if ( MVRI == None || MapIndex < 0 || MapIndex >= MVRI.MapList.Length )
        return;

    PRI = PlayerOwner().PlayerReplicationInfo;
    if ( PRI != None && PRI.bOnlySpectator && !PRI.bAdmin )
    {
        // xVoting ignores map votes from spectators, so say so here
        l_SelectedInfo.Caption = class'xVotingHandler'.default.lmsgSpectatorsCantVote;
    }
    else if ( MVRI.MapList[MapIndex].bEnabled || (PRI != None && PRI.bAdmin) )
    {
        // The card and active votes chip mark your vote once the server records it (SyncServerVote)
        MVRI.SendMapVote(MapIndex, GameConfigIndex);
        UpdateSelectedInfo(MapIndex);
    }
    else
    {
        PlayerOwner().ClientMessage(lmsgMapDisabled);
    }
}

function SendVote(GUIComponent Sender)
{
    local int MapIndex;

    if ( Sender == lb_VoteCountListBox.List )
    {
        Super.SendVote(Sender);
        return;
    }

    MapIndex = GetSelectedMap();
    if ( MapIndex > -1 )
        SendMapVoteFor(MapIndex, CurrentGameConfigIdx);
}

defaultproperties
{
    Begin Object Class=SHActiveVotesBar Name=ActiveVotesBar
        WinLeft=0.020000
        WinTop=0.044000
        WinWidth=0.960000
        WinHeight=0.042000
        TabOrder=8
        bBoundToParent=True
        bScaleToParent=True
    End Object
    av_ActiveVotes=SHActiveVotesBar'SHMapVote_v5.SHMapVotingPage.ActiveVotesBar'

    Begin Object Class=SHMapRateBar Name=RateBar
        WinLeft=0.020000
        WinTop=0.091000
        WinWidth=0.960000
        WinHeight=0.060000
        TabOrder=6
        bBoundToParent=True
        bScaleToParent=True
    End Object
    rb_RateBar=SHMapRateBar'SHMapVote_v5.SHMapVotingPage.RateBar'

    Begin Object Class=GUILabel Name=SearchLabel
        Caption="Search:"
        TextColor=(R=220,G=228,B=242,A=255)
        TextAlign=TXTA_Left
        WinLeft=0.281000
        WinTop=0.157000
        WinWidth=0.052000
        WinHeight=0.034000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    l_SearchLabel=GUILabel'SHMapVote_v5.SHMapVotingPage.SearchLabel'

    Begin Object Class=SHSearchEditBox Name=SearchEdit
        Hint="Type part of a map name to filter"
        WinLeft=0.334000
        WinTop=0.157000
        WinWidth=0.140000
        WinHeight=0.034000
        TabOrder=1
        bBoundToParent=True
        bScaleToParent=True
    End Object
    eb_Search=SHSearchEditBox'SHMapVote_v5.SHMapVotingPage.SearchEdit'

    Begin Object Class=GUIButton Name=ClearSearchBtn
        Caption="X"
        Hint="Clear search filter"
        WinLeft=0.476000
        WinTop=0.157000
        WinWidth=0.024000
        WinHeight=0.034000
        TabOrder=2
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_ClearSearch=GUIButton'SHMapVote_v5.SHMapVotingPage.ClearSearchBtn'

    Begin Object Class=GUIButton Name=FilterBtn
        Caption="Filter: All"
        Hint="Show all maps (click to filter to maps you liked)"
        WinLeft=0.504000
        WinTop=0.157000
        WinWidth=0.106000
        WinHeight=0.034000
        TabOrder=9
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_Filter=GUIButton'SHMapVote_v5.SHMapVotingPage.FilterBtn'

    Begin Object Class=GUIButton Name=ViewBtn
        Caption="List"
        Hint="Show a text list of maps"
        WinLeft=0.614000
        WinTop=0.157000
        WinWidth=0.054000
        WinHeight=0.034000
        TabOrder=7
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_View=GUIButton'SHMapVote_v5.SHMapVotingPage.ViewBtn'

    Begin Object Class=GUIButton Name=SortBtn
        Caption="Sort: A-Z"
        Hint="Cycle sort order"
        WinLeft=0.672000
        WinTop=0.157000
        WinWidth=0.130000
        WinHeight=0.034000
        TabOrder=3
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_Sort=GUIButton'SHMapVote_v5.SHMapVotingPage.SortBtn'

    Begin Object Class=GUIButton Name=ColsBtn
        Caption="3 Col"
        Hint="Toggle 3 or 4 columns"
        WinLeft=0.806000
        WinTop=0.157000
        WinWidth=0.064000
        WinHeight=0.034000
        TabOrder=4
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_Cols=GUIButton'SHMapVote_v5.SHMapVotingPage.ColsBtn'

    Begin Object Class=GUILabel Name=CountLabel
        Caption="0/0 maps"
        TextColor=(R=165,G=180,B=205,A=255)
        TextAlign=TXTA_Right
        WinLeft=0.874000
        WinTop=0.157000
        WinWidth=0.106000
        WinHeight=0.034000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    l_Count=GUILabel'SHMapVote_v5.SHMapVotingPage.CountLabel'

    Begin Object Class=SHMapCardGrid Name=MapCardGrid
        WinLeft=0.020000
        WinTop=0.197000
        WinWidth=0.940000
        WinHeight=0.583000
        TabOrder=5
        bBoundToParent=True
        bScaleToParent=True
    End Object
    g_MapGrid=SHMapCardGrid'SHMapVote_v5.SHMapVotingPage.MapCardGrid'

    Begin Object Class=GUIVertScrollBar Name=GridScrollBar
        Step=1
        WinLeft=0.962000
        WinTop=0.197000
        WinWidth=0.018000
        WinHeight=0.583000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    sb_Grid=GUIVertScrollBar'SHMapVote_v5.SHMapVotingPage.GridScrollBar'

    Begin Object Class=GUILabel Name=SelectedInfoLabel
        Caption="Click a map card to select and rate it; double-click (or Enter/Submit) to vote for it"
        TextColor=(R=200,G=214,B=235,A=255)
        TextAlign=TXTA_Left
        FontScale=FNS_Small
        WinLeft=0.020000
        WinTop=0.785000
        WinWidth=0.960000
        WinHeight=0.026000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    l_SelectedInfo=GUILabel'SHMapVote_v5.SHMapVotingPage.SelectedInfoLabel'

    // xVoting's map list box with a Votes column (List view; ApplyViewLayout
    // places it)
    Begin Object Class=SHMapVoteMapListBox Name=SHMapListBox
        HeaderColumnPerc(0)=0.520000
        HeaderColumnPerc(1)=0.160000
        HeaderColumnPerc(2)=0.160000
        HeaderColumnPerc(3)=0.160000
        DefaultListClass="SHMapVote_v5.SHMapVoteMapList"
        bVisibleWhenEmpty=True
        OnCreateComponent=SHMapListBox.InternalOnCreateComponent
        StyleName="ServerBrowserGrid"
        WinTop=0.371020
        WinLeft=0.020000
        WinWidth=0.960000
        WinHeight=0.293104
        bBoundToParent=True
        bScaleToParent=True
        OnRightClick=SHMapListBox.InternalOnRightClick
    End Object
    lb_MapListBox=SHMapVoteMapListBox'SHMapVote_v5.SHMapVotingPage.SHMapListBox'

    WinTop=0.030000
    WinLeft=0.060000
    WinWidth=0.880000
    WinHeight=0.940000
    DefaultLeft=0.060000
    DefaultTop=0.030000
    DefaultWidth=0.880000
    DefaultHeight=0.940000
    MinPageWidth=0.400000
    MinPageHeight=0.550000
    MaxPageWidth=0.960000
    MaxPageHeight=0.960000
    RateMapIdx=-1
    KeepVisibleMap=-1
    OnOpen=SHMapVotingPage.InternalOnOpen
}
