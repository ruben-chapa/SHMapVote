class SHMapVotingPage extends MapVotingPage;

var automated GUILabel          l_SearchLabel;
var automated SHSearchEditBox   eb_Search;
var automated GUIButton         b_ClearSearch;
var automated GUIButton         b_Sort;
var automated GUIButton         b_Cols;
var automated GUILabel          l_Count;
var automated SHMapCardGrid     g_MapGrid;
var automated GUIVertScrollBar  sb_Grid;
var automated GUILabel          l_SelectedInfo;
var automated GUILabel          l_RateCurrent;
var automated GUIButton         b_RateUp;
var automated GUIButton         b_RateDown;

var int CurrentGameConfigIdx;
var int SortMode; // 0=A-Z, 1=Most Played, 2=Least Played, 3=Seq, 4=Votes
var int TotalInGametype;
var int LocalRatingVote;
var string CachedCurrentMap;
var bool bUseAutoFocus;
var bool bPendingAutoFocus;
var bool bAspectAdjusted;

function InitComponent(GUIController MyController, GUIComponent MyOwner)
{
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

    // Compact Active Votes strip at top
    if ( lb_VoteCountListBox != None )
    {
        lb_VoteCountListBox.WinLeft = 0.020000;
        lb_VoteCountListBox.WinTop = 0.048000;
        lb_VoteCountListBox.WinWidth = 0.960000;
        lb_VoteCountListBox.WinHeight = 0.102000;
    }

    // Toolbar gametype dropdown
    if ( co_GameType != None )
    {
        co_GameType.WinLeft = 0.020000;
        co_GameType.WinTop = 0.158000;
        co_GameType.WinWidth = 0.300000;
        co_GameType.WinHeight = 0.035000;
        co_GameType.CaptionWidth = 0.380000;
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

    // Hook grid + scrollbar + search delegates
    g_MapGrid.MyScrollBar = sb_Grid;
    g_MapGrid.OnSelectionChanged = HandleGridSelectionChanged;
    g_MapGrid.OnCardDoubleClicked = HandleCardDoubleClicked;
    sb_Grid.PositionChanged = HandleScrollBarChanged;

    eb_Search.OnChange = SearchTextChanged;
    eb_Search.OnEscapePressed = HandleSearchEscape;
    eb_Search.OnEnterPressed = HandleSearchEnter;
    eb_Search.OnWheelScroll = HandleSearchWheel;

    b_ClearSearch.OnClick = ClearSearchClicked;
    b_Sort.OnClick = SortButtonClicked;
    b_Cols.OnClick = ColsButtonClicked;
    b_RateUp.OnClick = RateUpClicked;
    b_RateDown.OnClick = RateDownClicked;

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
    lb_VoteCountListBox.List.bDropTarget = True;

    co_GameType.OnChange = GameTypeChanged;
    f_Chat.OnSubmit = Submit;

    Packs = LoadPreviewPacks();
    g_MapGrid.SetPreviewSource(MVRI, Packs);
    UpdateColsCaption();
    UpdateRateUI();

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
}

function UpdateRateUI()
{
    local string LabelMap;

    LabelMap = CachedCurrentMap;
    if ( LabelMap == "" )
        LabelMap = PlayerOwner().GetURLMap(False);
    if ( Len(LabelMap) > 18 )
        LabelMap = Left(LabelMap, 16) $ "..";

    if ( LabelMap != "" )
        l_RateCurrent.Caption = "Rate " $ LabelMap $ ":";
    else
        l_RateCurrent.Caption = "Rate map:";

    if ( LocalRatingVote == 1 )
        b_RateUp.Caption = "[ Liked ]";
    else
        b_RateUp.Caption = "Thumbs Up";

    if ( LocalRatingVote == -1 )
        b_RateDown.Caption = "[ Disliked ]";
    else
        b_RateDown.Caption = "Thumbs Down";
}

function bool RateUpClicked(GUIComponent Sender)
{
    SubmitRate(1);
    return True;
}

function bool RateDownClicked(GUIComponent Sender)
{
    SubmitRate(-1);
    return True;
}

function SubmitRate(int VoteVal)
{
    local SHMapVoteClientHook Hook;

    Hook = class'SHMapVoteClientHook'.static.FindHook(PlayerOwner());
    if ( Hook != None )
    {
        Hook.ServerRateCurrentMap(VoteVal);
        LocalRatingVote = VoteVal;
        Hook.MyCurrentMapVote = VoteVal;
        UpdateRateUI();
    }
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
        ApplyFilterAndSort();
    }
}

function SearchTextChanged(GUIComponent Sender)
{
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
    g_MapGrid.ScrollRows(Delta);
}

function bool ClearSearchClicked(GUIComponent Sender)
{
    eb_Search.SetText("");
    ApplyFilterAndSort();
    eb_Search.SetFocus(None);
    return True;
}

function bool SortButtonClicked(GUIComponent Sender)
{
    SortMode = (SortMode + 1) % 5;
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

function UpdateSortCaption()
{
    switch ( SortMode )
    {
        case 0: b_Sort.Caption = "Sort: A-Z"; break;
        case 1: b_Sort.Caption = "Sort: Played"; break;
        case 2: b_Sort.Caption = "Sort: Least"; break;
        case 3: b_Sort.Caption = "Sort: Seq"; break;
        case 4: b_Sort.Caption = "Sort: Votes"; break;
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

function HandleGridSelectionChanged(int MapIndex)
{
    UpdateSelectedInfo(MapIndex);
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
        l_SelectedInfo.Caption = "Select a map card (double-click or Enter/Submit to vote)";
        return;
    }

    S = MVRI.MapList[MapIndex].MapName
      $ "   |   Played: " $ string(MVRI.MapList[MapIndex].PlayCount)
      $ "   |   Seq: " $ string(MVRI.MapList[MapIndex].Sequence)
      $ "   |   Votes: " $ string(g_MapGrid.GetMapVotes(MapIndex));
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

function ApplyFilterAndSort()
{
    local int m, p, PrevSelectedMap;
    local array<string> PrefixList;
    local string Query, MapUpper;
    local bool bMatchPrefix;

    if ( MVRI == None )
        return;

    PrevSelectedMap = g_MapGrid.GetSelectedMapIndex();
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

        g_MapGrid.VisibleMaps[g_MapGrid.VisibleMaps.Length] = m;
    }

    SortVisibleMaps();
    g_MapGrid.TopRow = 0;
    g_MapGrid.SetSelectedMapIndex(PrevSelectedMap);
    g_MapGrid.SyncScrollBar();

    l_Count.Caption = string(g_MapGrid.VisibleMaps.Length) $ "/" $ string(TotalInGametype) $ " maps";
    UpdateSelectedInfo(g_MapGrid.GetSelectedMapIndex());
}

function UpdateMapVoteCount(int UpdatedIndex, bool bRemoved)
{
    Super.UpdateMapVoteCount(UpdatedIndex, bRemoved);
    g_MapGrid.RefreshVoteCounts(CurrentGameConfigIdx);
    if ( SortMode == 4 )
        ApplyFilterAndSort();
    else
        UpdateSelectedInfo(g_MapGrid.GetSelectedMapIndex());
}

function SendVote(GUIComponent Sender)
{
    local int MapIndex, GameConfigIndex;

    if ( Sender == lb_VoteCountListBox.List )
    {
        Super.SendVote(Sender);
        return;
    }

    MapIndex = g_MapGrid.GetSelectedMapIndex();
    if ( MapIndex > -1 )
    {
        GameConfigIndex = CurrentGameConfigIdx;
        if ( MVRI.MapList[MapIndex].bEnabled || PlayerOwner().PlayerReplicationInfo.bAdmin )
        {
            g_MapGrid.SetLocalVote(MapIndex, GameConfigIndex);
            MVRI.SendMapVote(MapIndex, GameConfigIndex);
            UpdateSelectedInfo(MapIndex);
        }
        else
        {
            PlayerOwner().ClientMessage(lmsgMapDisabled);
        }
    }
}

defaultproperties
{
    Begin Object Class=GUILabel Name=SearchLabel
        Caption="Search:"
        TextColor=(R=220,G=228,B=242,A=255)
        TextAlign=TXTA_Left
        WinLeft=0.330000
        WinTop=0.158000
        WinWidth=0.058000
        WinHeight=0.035000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    l_SearchLabel=GUILabel'SHMapVote_v2.SHMapVotingPage.SearchLabel'

    Begin Object Class=SHSearchEditBox Name=SearchEdit
        Hint="Type part of a map name to filter"
        WinLeft=0.390000
        WinTop=0.158000
        WinWidth=0.230000
        WinHeight=0.035000
        TabOrder=1
        bBoundToParent=True
        bScaleToParent=True
    End Object
    eb_Search=SHSearchEditBox'SHMapVote_v2.SHMapVotingPage.SearchEdit'

    Begin Object Class=GUIButton Name=ClearSearchBtn
        Caption="X"
        Hint="Clear search filter"
        WinLeft=0.623000
        WinTop=0.158000
        WinWidth=0.028000
        WinHeight=0.035000
        TabOrder=2
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_ClearSearch=GUIButton'SHMapVote_v2.SHMapVotingPage.ClearSearchBtn'

    Begin Object Class=GUIButton Name=SortBtn
        Caption="Sort: A-Z"
        Hint="Cycle sort order"
        WinLeft=0.656000
        WinTop=0.158000
        WinWidth=0.145000
        WinHeight=0.035000
        TabOrder=3
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_Sort=GUIButton'SHMapVote_v2.SHMapVotingPage.SortBtn'

    Begin Object Class=GUIButton Name=ColsBtn
        Caption="3 Col"
        Hint="Toggle 3 or 4 columns"
        WinLeft=0.806000
        WinTop=0.158000
        WinWidth=0.068000
        WinHeight=0.035000
        TabOrder=4
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_Cols=GUIButton'SHMapVote_v2.SHMapVotingPage.ColsBtn'

    Begin Object Class=GUILabel Name=CountLabel
        Caption="0/0 maps"
        TextColor=(R=165,G=180,B=205,A=255)
        TextAlign=TXTA_Right
        WinLeft=0.878000
        WinTop=0.158000
        WinWidth=0.102000
        WinHeight=0.035000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    l_Count=GUILabel'SHMapVote_v2.SHMapVotingPage.CountLabel'

    Begin Object Class=SHMapCardGrid Name=MapCardGrid
        WinLeft=0.020000
        WinTop=0.201000
        WinWidth=0.940000
        WinHeight=0.580000
        TabOrder=5
        bBoundToParent=True
        bScaleToParent=True
    End Object
    g_MapGrid=SHMapCardGrid'SHMapVote_v2.SHMapVotingPage.MapCardGrid'

    Begin Object Class=GUIVertScrollBar Name=GridScrollBar
        Step=1
        WinLeft=0.962000
        WinTop=0.201000
        WinWidth=0.018000
        WinHeight=0.580000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    sb_Grid=GUIVertScrollBar'SHMapVote_v2.SHMapVotingPage.GridScrollBar'

    Begin Object Class=GUILabel Name=SelectedInfoLabel
        Caption="Select a map card (double-click or Enter/Submit to vote)"
        TextColor=(R=200,G=214,B=235,A=255)
        TextAlign=TXTA_Left
        FontScale=FNS_Small
        WinLeft=0.020000
        WinTop=0.785000
        WinWidth=0.595000
        WinHeight=0.028000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    l_SelectedInfo=GUILabel'SHMapVote_v2.SHMapVotingPage.SelectedInfoLabel'

    Begin Object Class=GUILabel Name=RateCurrentLabel
        Caption="Rate map:"
        TextColor=(R=180,G=198,B=226,A=255)
        TextAlign=TXTA_Right
        FontScale=FNS_Small
        WinLeft=0.618000
        WinTop=0.785000
        WinWidth=0.148000
        WinHeight=0.028000
        bBoundToParent=True
        bScaleToParent=True
    End Object
    l_RateCurrent=GUILabel'SHMapVote_v2.SHMapVotingPage.RateCurrentLabel'

    Begin Object Class=GUIButton Name=RateUpBtn
        Caption="Thumbs Up"
        Hint="Give the current map a Thumbs Up (or type !like in chat)"
        WinLeft=0.770000
        WinTop=0.783000
        WinWidth=0.102000
        WinHeight=0.032000
        TabOrder=6
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_RateUp=GUIButton'SHMapVote_v2.SHMapVotingPage.RateUpBtn'

    Begin Object Class=GUIButton Name=RateDownBtn
        Caption="Thumbs Down"
        Hint="Give the current map a Thumbs Down (or type !dislike in chat)"
        WinLeft=0.876000
        WinTop=0.783000
        WinWidth=0.104000
        WinHeight=0.032000
        TabOrder=7
        bBoundToParent=True
        bScaleToParent=True
    End Object
    b_RateDown=GUIButton'SHMapVote_v2.SHMapVotingPage.RateDownBtn'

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
    OnOpen=SHMapVotingPage.InternalOnOpen
}
