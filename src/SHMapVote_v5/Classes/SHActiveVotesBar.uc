class SHActiveVotesBar extends GUIComponent;

struct VoteChip
{
    var int MapIdx;
    var int GameIdx;
    var int VoteCount;
    var float X, Y, W, H;
    var bool bIsMore;
};

var VotingReplicationInfo MVRI;
var int CurrentGameConfigIdx;
var int LocalVotedMapIndex;
var int LocalVotedGameConfigIndex;

var array<VoteChip> Chips;
var int HoveredChip;
var int LastClickMap;
var int LastClickGame;
var float LastClickTime;
var float LastClickMouseX, LastClickMouseY; // Where the mouse was at the last chip click
var float LastActivateTime;

delegate OnChipSelected(int MapIdx, int GameIdx);
delegate OnChipDoubleClicked(int MapIdx, int GameIdx);
delegate OnMoreClicked();

function InitComponent(GUIController MyController, GUIComponent MyOwner)
{
    Super.InitComponent(MyController, MyOwner);
    OnDraw = InternalOnDraw;
    OnClick = InternalOnClick;
    OnDblClick = InternalOnDblClick;
}

function SetVoteSource(VotingReplicationInfo InMVRI, int InGameConfigIdx)
{
    MVRI = InMVRI;
    CurrentGameConfigIdx = InGameConfigIdx;
}

function SetLocalVote(int MapIdx, int GameIdx)
{
    LocalVotedMapIndex = MapIdx;
    LocalVotedGameConfigIndex = GameIdx;
}

function Font GetSafeFont(string FontName, int FontX)
{
    local GUIFont GF;

    if ( Controller == None )
        return None;
    GF = Controller.GetMenuFont(FontName);
    if ( GF != None )
        return GF.GetFont(FontX);
    return None;
}

function string TruncateToWidth(Canvas C, string S, float MaxW)
{
    local float W, H;
    local int L;

    if ( MaxW <= 8.0 || S == "" )
        return "";

    C.TextSize(S, W, H);
    if ( W <= MaxW )
        return S;

    L = Len(S);
    while ( L > 1 )
    {
        L--;
        C.TextSize(Left(S, L) $ "...", W, H);
        if ( W <= MaxW )
            return Left(S, L) $ "...";
    }
    return Left(S, 1);
}

function DrawSolidRect(Canvas C, float X, float Y, float W, float H, byte R, byte G, byte B, byte A)
{
    if ( W <= 0.0 || H <= 0.0 )
        return;
    C.SetDrawColor(R, G, B, A);
    C.SetPos(X, Y);
    C.DrawTileClipped(Texture'SHMapVote_v5.UI.WhiteTex', W, H, 0, 0, 8, 8);
}

function DrawOutline(Canvas C, float X, float Y, float W, float H, float Thick, byte R, byte G, byte B, byte A)
{
    DrawSolidRect(C, X, Y, W, Thick, R, G, B, A);
    DrawSolidRect(C, X, Y + H - Thick, W, Thick, R, G, B, A);
    DrawSolidRect(C, X, Y, Thick, H, R, G, B, A);
    DrawSolidRect(C, X + W - Thick, Y, Thick, H, R, G, B, A);
}

function int HitTestChip(float MX, float MY)
{
    local int i;

    for ( i = 0; i < Chips.Length; i++ )
    {
        if ( MX >= Chips[i].X && MX <= Chips[i].X + Chips[i].W
          && MY >= Chips[i].Y && MY <= Chips[i].Y + Chips[i].H )
            return i;
    }
    return -1;
}

function bool JustActivated(float Now)
{
    return (Now - LastActivateTime) >= 0.0 && (Now - LastActivateTime) <= 0.25;
}

// True if this click is the second click of a double-click on the last clicked
// chip: soon after it, with the mouse (almost) where it was. A first click on
// another gametype's chip switches the Mode, which relabels and moves the
// chips, so the chip under the mouse now may not be the one double-clicked.
function bool IsSecondClickInPlace(float Now, float MaxDelay)
{
    return LastClickMap >= 0
        && (Now - LastClickTime) >= 0.0 && (Now - LastClickTime) <= MaxDelay
        && Abs(Controller.MouseX - LastClickMouseX) <= 4.0
        && Abs(Controller.MouseY - LastClickMouseY) <= 4.0;
}

// Vote for the chip of the last click.
function ActivateLastClickedChip(float Now)
{
    local int MapIdx, GameIdx;

    MapIdx = LastClickMap;
    GameIdx = LastClickGame;
    LastClickMap = -1;
    LastClickGame = -1;
    LastClickTime = 0.0;
    LastActivateTime = Now;
    OnChipSelected(MapIdx, GameIdx);
    OnChipDoubleClicked(MapIdx, GameIdx);
}

function bool InternalOnDraw(Canvas C)
{
    local float OldClipX, OldClipY;
    local byte OldStyle;
    local color OldColor;
    local font OldFont, HeadFont, ChipFont, HintFont;
    local float L, T, W, H;
    local int FontX, i, j, Best, Tmp, MapIdx, GameIdx, Votes, Remaining;
    local array<int> Order;
    local float HeadW, HeadH, CurX, ChipY, ChipH, ChipGap, RightEdge;
    local float CountW, CountH, CountBoxW, LabelW, LabelH, ChipW, MoreW, MoreH, HintW, HintH;
    local string Label, CountStr, MoreStr, HintStr, EmptyStr, Acro;
    local bool bMyVote, bLeader, bHov;
    local VoteChip VC;

    OldClipX = C.ClipX;
    OldClipY = C.ClipY;
    OldStyle = C.Style;
    OldColor = C.DrawColor;
    OldFont = C.Font;

    L = ActualLeft();
    T = ActualTop();
    W = ActualWidth();
    H = ActualHeight();

    C.Style = 5; // STY_Alpha
    C.SetClip((L - C.OrgX) + W, (T - C.OrgY) + H);

    // Gather active votes across all gametypes
    if ( MVRI != None )
    {
        for ( i = 0; i < MVRI.MapVoteCount.Length; i++ )
        {
            MapIdx = MVRI.MapVoteCount[i].MapIndex;
            GameIdx = MVRI.MapVoteCount[i].GameConfigIndex;
            if ( MVRI.MapVoteCount[i].VoteCount > 0
              && MapIdx >= 0 && MapIdx < MVRI.MapList.Length
              && GameIdx >= 0 && GameIdx < MVRI.GameConfig.Length )
                Order[Order.Length] = i;
        }
    }

    // Sort highest votes first, then alphabetically by map name
    for ( i = 0; i < Order.Length; i++ )
    {
        Best = i;
        for ( j = i + 1; j < Order.Length; j++ )
        {
            if ( MVRI.MapVoteCount[Order[j]].VoteCount > MVRI.MapVoteCount[Order[Best]].VoteCount )
                Best = j;
            else if ( MVRI.MapVoteCount[Order[j]].VoteCount == MVRI.MapVoteCount[Order[Best]].VoteCount
                   && Caps(MVRI.MapList[MVRI.MapVoteCount[Order[j]].MapIndex].MapName) < Caps(MVRI.MapList[MVRI.MapVoteCount[Order[Best]].MapIndex].MapName) )
                Best = j;
        }
        if ( Best != i )
        {
            Tmp = Order[i];
            Order[i] = Order[Best];
            Order[Best] = Tmp;
        }
    }

    // Bar background & accent stripe
    if ( Order.Length > 0 )
    {
        DrawSolidRect(C, L, T, W, H, 16, 24, 38, 248);
        DrawOutline(C, L, T, W, H, 1.0, 62, 98, 158, 255);
        DrawSolidRect(C, L, T, 5.0, H, 59, 130, 246, 255);
    }
    else
    {
        DrawSolidRect(C, L, T, W, H, 14, 19, 29, 240);
        DrawOutline(C, L, T, W, H, 1.0, 44, 54, 72, 255);
        DrawSolidRect(C, L, T, 5.0, H, 72, 92, 126, 255);
    }

    FontX = Min(C.SizeX, int(float(C.SizeY) * 1.78));
    HeadFont = GetSafeFont("UT2SmallHeaderFont", FontX);
    ChipFont = GetSafeFont("UT2SmallFont", FontX);
    HintFont = ChipFont;
    if ( HeadFont == None ) HeadFont = OldFont;
    if ( ChipFont == None ) ChipFont = HeadFont;
    if ( HintFont == None ) HintFont = ChipFont;

    C.Font = HeadFont;
    Label = "ACTIVE VOTES:";
    C.TextSize(Label, HeadW, HeadH);
    if ( Order.Length > 0 )
        C.SetDrawColor(125, 185, 255, 255);
    else
        C.SetDrawColor(140, 158, 186, 255);
    C.SetPos(L + 14.0, T + (H - HeadH) * 0.5);
    C.DrawTextClipped(Label, False);

    CurX = L + 14.0 + HeadW + 14.0;
    RightEdge = L + W - 12.0;
    Chips.Length = 0;

    if ( Order.Length == 0 )
    {
        C.Font = ChipFont;
        EmptyStr = "No votes yet - double-click any map below to nominate";
        C.TextSize(EmptyStr, LabelW, LabelH);
        C.SetDrawColor(155, 172, 198, 255);
        C.SetPos(CurX, T + (H - LabelH) * 0.5);
        C.DrawTextClipped(TruncateToWidth(C, EmptyStr, RightEdge - CurX), False);
    }
    else
    {
        ChipH = FClamp(H - 10.0, 22.0, 32.0);
        ChipY = T + (H - ChipH) * 0.5;
        ChipGap = 8.0;

        C.Font = HintFont;
        HintStr = "Double-click to vote";
        C.TextSize(HintStr, HintW, HintH);

        for ( i = 0; i < Order.Length; i++ )
        {
            MapIdx = MVRI.MapVoteCount[Order[i]].MapIndex;
            GameIdx = MVRI.MapVoteCount[Order[i]].GameConfigIndex;
            Votes = MVRI.MapVoteCount[Order[i]].VoteCount;

            Label = MVRI.MapList[MapIdx].MapName;
            if ( GameIdx != CurrentGameConfigIdx && MVRI.GameConfig.Length > 1 )
            {
                Acro = MVRI.GameConfig[GameIdx].GameName;
                if ( Len(Acro) > 12 )
                    Acro = Left(Acro, 10) $ "..";
                if ( Acro != "" )
                    Label $= " (" $ Acro $ ")";
            }

            C.Font = ChipFont;
            CountStr = string(Votes);
            C.TextSize(CountStr, CountW, CountH);
            CountBoxW = FMax(22.0, CountW + 12.0);

            Label = TruncateToWidth(C, Label, FClamp(W * 0.20, 130.0, 260.0));
            C.TextSize(Label, LabelW, LabelH);
            ChipW = CountBoxW + 8.0 + LabelW + 10.0;

            Remaining = Order.Length - i;
            if ( Remaining > 1 )
            {
                MoreStr = "+" $ string(Remaining) $ " more";
                C.TextSize(MoreStr, MoreW, MoreH);
                MoreW += 18.0;
                if ( CurX + ChipW + ChipGap + MoreW > RightEdge )
                    break;
            }
            else if ( CurX + ChipW > RightEdge )
            {
                break;
            }

            VC.MapIdx = MapIdx;
            VC.GameIdx = GameIdx;
            VC.VoteCount = Votes;
            VC.X = CurX;
            VC.Y = ChipY;
            VC.W = ChipW;
            VC.H = ChipH;
            VC.bIsMore = False;
            Chips[Chips.Length] = VC;

            CurX += ChipW + ChipGap;
        }

        // If some maps did not fit, add clickable "+N more" chip
        Remaining = Order.Length - Chips.Length;
        if ( Remaining > 0 )
        {
            C.Font = ChipFont;
            MoreStr = "+" $ string(Remaining) $ " more";
            C.TextSize(MoreStr, MoreW, MoreH);
            MoreW += 18.0;
            if ( CurX + MoreW <= RightEdge + 2.0 )
            {
                VC.MapIdx = -1;
                VC.GameIdx = -1;
                VC.VoteCount = Remaining;
                VC.X = CurX;
                VC.Y = ChipY;
                VC.W = MoreW;
                VC.H = ChipH;
                VC.bIsMore = True;
                Chips[Chips.Length] = VC;
                CurX += MoreW + ChipGap;
            }
        }

        if ( Controller != None )
            HoveredChip = HitTestChip(Controller.MouseX, Controller.MouseY);
        else
            HoveredChip = -1;

        for ( i = 0; i < Chips.Length; i++ )
        {
            VC = Chips[i];
            bHov = (i == HoveredChip);

            if ( VC.bIsMore )
            {
                C.Font = ChipFont;
                MoreStr = "+" $ string(VC.VoteCount) $ " more";
                C.TextSize(MoreStr, MoreW, MoreH);
                if ( bHov )
                {
                    DrawSolidRect(C, VC.X, VC.Y, VC.W, VC.H, 42, 56, 82, 245);
                    DrawOutline(C, VC.X, VC.Y, VC.W, VC.H, 1.5, 110, 165, 245, 255);
                }
                else
                {
                    DrawSolidRect(C, VC.X, VC.Y, VC.W, VC.H, 28, 36, 52, 240);
                    DrawOutline(C, VC.X, VC.Y, VC.W, VC.H, 1.0, 74, 92, 126, 255);
                }
                C.SetDrawColor(210, 224, 246, 255);
                C.SetPos(VC.X + (VC.W - MoreW) * 0.5, VC.Y + (VC.H - MoreH) * 0.5);
                C.DrawTextClipped(MoreStr, False);
                continue;
            }

            bMyVote = (VC.MapIdx == LocalVotedMapIndex && VC.GameIdx == LocalVotedGameConfigIndex);
            bLeader = (i == 0);

            Label = MVRI.MapList[VC.MapIdx].MapName;
            if ( VC.GameIdx != CurrentGameConfigIdx && MVRI.GameConfig.Length > 1 )
            {
                Acro = MVRI.GameConfig[VC.GameIdx].GameName;
                if ( Len(Acro) > 12 )
                    Acro = Left(Acro, 10) $ "..";
                if ( Acro != "" )
                    Label $= " (" $ Acro $ ")";
            }

            C.Font = ChipFont;
            CountStr = string(VC.VoteCount);
            C.TextSize(CountStr, CountW, CountH);
            CountBoxW = FMax(22.0, CountW + 12.0);
            Label = TruncateToWidth(C, Label, VC.W - CountBoxW - 18.0);
            C.TextSize(Label, LabelW, LabelH);

            if ( bMyVote )
            {
                if ( bHov )
                    DrawSolidRect(C, VC.X, VC.Y, VC.W, VC.H, 24, 72, 48, 250);
                else
                    DrawSolidRect(C, VC.X, VC.Y, VC.W, VC.H, 18, 52, 36, 248);
                DrawSolidRect(C, VC.X, VC.Y, CountBoxW, VC.H, 22, 163, 74, 255);
                DrawOutline(C, VC.X, VC.Y, VC.W, VC.H, 1.5, 74, 222, 128, 255);
            }
            else if ( bLeader )
            {
                if ( bHov )
                    DrawSolidRect(C, VC.X, VC.Y, VC.W, VC.H, 32, 52, 86, 250);
                else
                    DrawSolidRect(C, VC.X, VC.Y, VC.W, VC.H, 24, 38, 62, 248);
                DrawSolidRect(C, VC.X, VC.Y, CountBoxW, VC.H, 37, 99, 235, 255);
                DrawOutline(C, VC.X, VC.Y, VC.W, VC.H, 1.5, 96, 165, 250, 255);
            }
            else
            {
                if ( bHov )
                {
                    DrawSolidRect(C, VC.X, VC.Y, VC.W, VC.H, 34, 46, 68, 250);
                    DrawSolidRect(C, VC.X, VC.Y, CountBoxW, VC.H, 68, 108, 172, 255);
                    DrawOutline(C, VC.X, VC.Y, VC.W, VC.H, 1.5, 110, 165, 245, 255);
                }
                else
                {
                    DrawSolidRect(C, VC.X, VC.Y, VC.W, VC.H, 24, 31, 45, 245);
                    DrawSolidRect(C, VC.X, VC.Y, CountBoxW, VC.H, 51, 78, 122, 255);
                    DrawOutline(C, VC.X, VC.Y, VC.W, VC.H, 1.0, 68, 86, 118, 255);
                }
            }

            C.SetDrawColor(255, 255, 255, 255);
            C.SetPos(VC.X + (CountBoxW - CountW) * 0.5, VC.Y + (VC.H - CountH) * 0.5);
            C.DrawTextClipped(CountStr, False);

            if ( bMyVote )
                C.SetDrawColor(232, 255, 240, 255);
            else
                C.SetDrawColor(232, 238, 248, 255);
            C.SetPos(VC.X + CountBoxW + 8.0, VC.Y + (VC.H - LabelH) * 0.5);
            C.DrawTextClipped(Label, False);
        }

        if ( CurX + HintW + 8.0 <= RightEdge )
        {
            C.Font = HintFont;
            C.SetDrawColor(135, 155, 185, 220);
            C.SetPos(RightEdge - HintW, T + (H - HintH) * 0.5);
            C.DrawTextClipped(HintStr, False);
        }
    }

    C.ClipX = OldClipX;
    C.ClipY = OldClipY;
    C.Style = OldStyle;
    C.DrawColor = OldColor;
    C.Font = OldFont;
    return True;
}

function bool InternalOnClick(GUIComponent Sender)
{
    local int Hit;
    local float Now;
    local VoteChip VC;

    if ( Controller == None )
        return True;

    // Second click of a double-click the controller didn't report as one (it
    // wants the mouse perfectly still): vote for the chip of the first click
    Now = PlayerOwner().Level.TimeSeconds;
    if ( IsSecondClickInPlace(Now, 0.45) )
    {
        ActivateLastClickedChip(Now);
        return True;
    }

    Hit = HitTestChip(Controller.MouseX, Controller.MouseY);
    if ( Hit < 0 || Hit >= Chips.Length )
        return True;

    VC = Chips[Hit];
    if ( VC.bIsMore )
    {
        LastClickMap = -1; // a double-click on "+N more" never votes
        LastClickGame = -1;
        OnMoreClicked();
        return True;
    }

    if ( JustActivated(Now) )
        return True;

    // The mouse moved between the clicks: vote only if both hit the same chip
    if ( VC.MapIdx == LastClickMap && VC.GameIdx == LastClickGame && (Now - LastClickTime) >= 0.0 && (Now - LastClickTime) <= 0.45 )
    {
        LastClickMap = -1;
        LastClickGame = -1;
        LastClickTime = 0.0;
        LastActivateTime = Now;
        OnChipSelected(VC.MapIdx, VC.GameIdx);
        OnChipDoubleClicked(VC.MapIdx, VC.GameIdx);
        return True;
    }

    LastClickMap = VC.MapIdx;
    LastClickGame = VC.GameIdx;
    LastClickTime = Now;
    LastClickMouseX = Controller.MouseX;
    LastClickMouseY = Controller.MouseY;
    OnChipSelected(VC.MapIdx, VC.GameIdx);
    return True;
}

function bool InternalOnDblClick(GUIComponent Sender)
{
    local int Hit;
    local float Now;
    local VoteChip VC;

    if ( Controller == None )
        return True;

    // Vote for the chip under the first click even if our first click moved the
    // chips. The controller already timed the double-click (0.5 s of real time,
    // 0.55 s of game time at the usual game speed); this only skips a first
    // click left over from earlier.
    Now = PlayerOwner().Level.TimeSeconds;
    if ( IsSecondClickInPlace(Now, 0.6) )
    {
        ActivateLastClickedChip(Now);
        return True;
    }

    Hit = HitTestChip(Controller.MouseX, Controller.MouseY);
    if ( Hit < 0 || Hit >= Chips.Length )
        return True;

    VC = Chips[Hit];
    if ( VC.bIsMore )
    {
        LastClickMap = -1; // a double-click on "+N more" never votes
        LastClickGame = -1;
        OnMoreClicked();
        return True;
    }

    if ( JustActivated(Now) )
        return True;

    if ( VC.MapIdx == LastClickMap && VC.GameIdx == LastClickGame )
    {
        LastClickMap = -1;
        LastClickGame = -1;
        LastClickTime = 0.0;
        LastActivateTime = Now;
        OnChipSelected(VC.MapIdx, VC.GameIdx);
        OnChipDoubleClicked(VC.MapIdx, VC.GameIdx);
    }
    else
    {
        LastClickMap = VC.MapIdx;
        LastClickGame = VC.GameIdx;
        LastClickTime = Now;
        LastClickMouseX = Controller.MouseX;
        LastClickMouseY = Controller.MouseY;
        OnChipSelected(VC.MapIdx, VC.GameIdx);
    }
    return True;
}

defaultproperties
{
    LocalVotedMapIndex=-1
    LocalVotedGameConfigIndex=-1
    HoveredChip=-1
    LastClickMap=-1
    LastClickGame=-1
    LastActivateTime=-10.000000
    bAcceptsInput=True
    bBoundToParent=True
    bScaleToParent=True
}
