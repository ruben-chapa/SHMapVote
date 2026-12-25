class SHMapCardGrid extends GUIComponent;

#exec TEXTURE IMPORT NAME=WhiteTex GROUP=UI FILE=Textures\WhiteTex.dds MIPS=OFF ALPHA=0 DXT=1 LODSET=LODSET_Interface
#exec TEXTURE IMPORT NAME=NoPreviewTex GROUP=UI FILE=Textures\NoPreviewTex.dds MIPS=OFF ALPHA=0 DXT=1 LODSET=LODSET_Interface

struct ResolvedPreview
{
    var Texture Tex;
    var int U;
    var int V;
    var int UL;
    var int VL;
    var bool bFound;
};

var VotingReplicationInfo MVRI;
var int GameConfigIndex;
var int LocalVotedMapIndex;
var int LocalVotedGameConfigIndex;
var array<ResolvedPreview> Previews;
var array<int> VisibleMaps;
var array<int> MapVotes;
var SHMapVoteClientHook RatingsHook; // like/dislike totals per map; set by the page

var int NumCols;
var int TopRow;
var int VisibleRows;
var int SelectedPos;
var int HoveredPos;

var float LastClickTime;
var int LastClickMap;     // Map of the last single click, -1 = none
var float LastActivateTime; // When a double-click last voted

var GUIVertScrollBar MyScrollBar;

// Cached layout metrics updated during Draw
var float CachedGridL, CachedGridT, CachedGridW, CachedGridH;
var float CachedPad, CachedCardW, CachedThumbH, CachedInfoH, CachedCardH;

delegate OnSelectionChanged(int MapIndex);
delegate OnCardDoubleClicked(int MapIndex);

function InitComponent(GUIController MyController, GUIComponent MyOwner)
{
    Super.InitComponent(MyController, MyOwner);
    OnDraw = InternalOnDraw;
    OnClick = InternalOnClick;
    OnDblClick = InternalOnDblClick;
    OnKeyEvent = InternalOnKeyEvent;
}

function SetPreviewSource(VotingReplicationInfo InMVRI, array< class<SHMapPreviewPack> > Packs)
{
    local int i, p, e;
    local string MapName;
    local class<SHMapPreviewPack> PackClass;

    MVRI = InMVRI;
    Previews.Length = 0;

    if ( MVRI == None )
        return;

    Previews.Length = MVRI.MapList.Length;
    for ( i = 0; i < MVRI.MapList.Length; i++ )
    {
        MapName = MVRI.MapList[i].MapName;
        Previews[i].Tex = Texture'NoPreviewTex';
        Previews[i].U = 0;
        Previews[i].V = 0;
        Previews[i].UL = Texture'NoPreviewTex'.USize;
        Previews[i].VL = Texture'NoPreviewTex'.VSize;
        Previews[i].bFound = False;

        for ( p = Packs.Length - 1; p >= 0; p-- )
        {
            PackClass = Packs[p];
            if ( PackClass == None )
                continue;

            for ( e = 0; e < PackClass.default.Entries.Length; e++ )
            {
                if ( PackClass.default.Entries[e].MapName ~= MapName )
                {
                    if ( PackClass.default.Entries[e].AtlasIdx >= 0
                      && PackClass.default.Entries[e].AtlasIdx < PackClass.default.Atlases.Length
                      && PackClass.default.Atlases[PackClass.default.Entries[e].AtlasIdx] != None )
                    {
                        Previews[i].Tex = PackClass.default.Atlases[PackClass.default.Entries[e].AtlasIdx];
                        Previews[i].U = PackClass.default.Entries[e].U;
                        Previews[i].V = PackClass.default.Entries[e].V;
                        Previews[i].UL = PackClass.default.Entries[e].UL;
                        Previews[i].VL = PackClass.default.Entries[e].VL;
                        Previews[i].bFound = True;
                        break;
                    }
                }
            }
            if ( Previews[i].bFound )
                break;
        }
    }
}

function bool GetPreviewForMapName(string MapName, out Texture OutTex, out int OutU, out int OutV, out int OutUL, out int OutVL)
{
    local int i;

    OutTex = None;
    OutU = 0;
    OutV = 0;
    OutUL = 0;
    OutVL = 0;

    if ( MVRI == None || MapName == "" )
        return False;

    for ( i = 0; i < MVRI.MapList.Length && i < Previews.Length; i++ )
    {
        if ( MVRI.MapList[i].MapName ~= MapName )
        {
            if ( Previews[i].bFound && Previews[i].Tex != None )
            {
                OutTex = Previews[i].Tex;
                OutU = Previews[i].U;
                OutV = Previews[i].V;
                OutUL = Previews[i].UL;
                OutVL = Previews[i].VL;
                return True;
            }
            return False;
        }
    }
    return False;
}

function RefreshVoteCounts(int InGameConfigIndex)
{
    local int i, mIdx;

    GameConfigIndex = InGameConfigIndex;
    MapVotes.Length = 0;
    if ( MVRI == None )
        return;

    MapVotes.Length = MVRI.MapList.Length;
    for ( i = 0; i < MVRI.MapVoteCount.Length; i++ )
    {
        if ( MVRI.MapVoteCount[i].GameConfigIndex == GameConfigIndex )
        {
            mIdx = MVRI.MapVoteCount[i].MapIndex;
            if ( mIdx >= 0 && mIdx < MapVotes.Length )
                MapVotes[mIdx] = MVRI.MapVoteCount[i].VoteCount;
        }
    }
}

function SetLocalVote(int MapIdx, int GameIdx)
{
    LocalVotedMapIndex = MapIdx;
    LocalVotedGameConfigIndex = GameIdx;
}

function int GetMapVotes(int MapIndex)
{
    if ( MapIndex >= 0 && MapIndex < MapVotes.Length )
        return MapVotes[MapIndex];
    return 0;
}

function int GetSelectedMapIndex()
{
    if ( SelectedPos >= 0 && SelectedPos < VisibleMaps.Length )
        return VisibleMaps[SelectedPos];
    return -1;
}

function SetSelectedMapIndex(int MapIndex)
{
    local int i;

    SelectedPos = -1;
    for ( i = 0; i < VisibleMaps.Length; i++ )
    {
        if ( VisibleMaps[i] == MapIndex )
        {
            SelectedPos = i;
            break;
        }
    }
    OnSelectionChanged(GetSelectedMapIndex());
}

function SetColumns(int Cols)
{
    if ( Cols != 3 && Cols != 4 )
        Cols = 3;
    NumCols = Cols;
    TopRow = 0;
    SyncScrollBar();
}

function ScrollRows(int DeltaRows)
{
    local int TotalRows, MaxTop;

    if ( NumCols < 1 )
        NumCols = 3;
    if ( VisibleRows < 1 )
        VisibleRows = 2;

    TotalRows = (VisibleMaps.Length + NumCols - 1) / NumCols;
    MaxTop = Max(0, TotalRows - VisibleRows);
    TopRow = Clamp(TopRow + DeltaRows, 0, MaxTop);
    SyncScrollBar();
}

function SetTopRow(int NewTop)
{
    local int TotalRows, MaxTop;

    if ( NumCols < 1 )
        NumCols = 3;
    if ( VisibleRows < 1 )
        VisibleRows = 2;

    TotalRows = (VisibleMaps.Length + NumCols - 1) / NumCols;
    MaxTop = Max(0, TotalRows - VisibleRows);
    TopRow = Clamp(NewTop, 0, MaxTop);
    SyncScrollBar();
}

function SyncScrollBar()
{
    local int TotalRows, MaxTop;

    if ( NumCols < 1 )
        NumCols = 3;
    if ( VisibleRows < 1 )
        VisibleRows = 2;

    TotalRows = (VisibleMaps.Length + NumCols - 1) / NumCols;
    MaxTop = Max(0, TotalRows - VisibleRows);
    TopRow = Clamp(TopRow, 0, MaxTop);

    if ( MyScrollBar == None )
        return;

    if ( MaxTop <= 0 )
    {
        MyScrollBar.ItemCount = 0;
        MyScrollBar.ItemsPerPage = 1;
        MyScrollBar.BigStep = 1;
        MyScrollBar.CurPos = 0;
        MyScrollBar.AlignThumb();
        MyScrollBar.DisableMe();
    }
    else
    {
        MyScrollBar.EnableMe();
        MyScrollBar.ItemCount = TotalRows;
        MyScrollBar.ItemsPerPage = VisibleRows;
        MyScrollBar.BigStep = Max(1, VisibleRows - 1);
        MyScrollBar.CurPos = TopRow;
        MyScrollBar.AlignThumb();
    }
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
    C.DrawTileClipped(Texture'WhiteTex', W, H, 0, 0, 8, 8);
}

function DrawOutline(Canvas C, float X, float Y, float W, float H, float Thick, byte R, byte G, byte B, byte A)
{
    DrawSolidRect(C, X, Y, W, Thick, R, G, B, A);
    DrawSolidRect(C, X, Y + H - Thick, W, Thick, R, G, B, A);
    DrawSolidRect(C, X, Y, Thick, H, R, G, B, A);
    DrawSolidRect(C, X + W - Thick, Y, Thick, H, R, G, B, A);
}

function DrawBadge(Canvas C, float X, float Y, string Text, byte BR, byte BG, byte BB, byte BA, byte TR, byte TG, byte TB)
{
    local float TW, TH, BW, BH;

    C.TextSize(Text, TW, TH);
    BW = TW + 12.0;
    BH = TH + 4.0;
    DrawSolidRect(C, X, Y, BW, BH, BR, BG, BB, BA);
    C.SetDrawColor(TR, TG, TB, 255);
    C.SetPos(X + 6.0, Y + 2.0);
    C.DrawTextClipped(Text, False);
}

function int GetMyMapRating(int MapIdx)
{
    local int V;

    if ( RatingsHook == None )
        return 0;
    V = RatingsHook.GetMyMapVote(MapIdx);
    if ( V == 0 && MVRI != None && MapIdx >= 0 && MapIdx < MVRI.MapList.Length
      && MVRI.MapList[MapIdx].MapName ~= RatingsHook.CurrentMapName )
        return RatingsHook.MyCurrentMapVote;
    return V;
}

// A thumb icon and its count on a card's metadata line, in the colour of the
// LIKE or DISLIKE button (grey for 0). Returns the width drawn.
function float DrawRatingCount(Canvas C, float X, float Y, float Size, Texture Icon, int Count, byte R, byte G, byte B)
{
    local float TW, TH;

    if ( Count == 0 )
    {
        R = 147;
        G = 160;
        B = 184;
    }
    C.SetDrawColor(R, G, B, 255);
    C.SetPos(X, Y);
    C.DrawTileClipped(Icon, Size, Size, 0, 0, Icon.USize, Icon.VSize);
    C.TextSize(string(Count), TW, TH);
    C.SetPos(X + Size + 3.0, Y);
    C.DrawTextClipped(string(Count), False);
    return Size + 3.0 + TW;
}

function int HitTest(float MX, float MY)
{
    local int StartIdx, RelRow, Col, Pos;
    local float RelX, RelY, CardX, CardY, GridLeftOffset;

    if ( CachedCardW <= 0.0 || CachedCardH <= 0.0 )
        return -1;

    if ( MX < CachedGridL || MX > CachedGridL + CachedGridW
      || MY < CachedGridT || MY > CachedGridT + CachedGridH )
        return -1;

    GridLeftOffset = (CachedGridW - (CachedCardW * float(NumCols) + CachedPad * float(NumCols + 1))) * 0.5;
    if ( GridLeftOffset < 0.0 )
        GridLeftOffset = 0.0;

    RelX = MX - CachedGridL - GridLeftOffset - CachedPad;
    RelY = MY - CachedGridT - CachedPad;
    if ( RelX < 0.0 || RelY < 0.0 )
        return -1;

    Col = int(RelX / (CachedCardW + CachedPad));
    RelRow = int(RelY / (CachedCardH + CachedPad));
    if ( Col < 0 || Col >= NumCols || RelRow < 0 )
        return -1;

    CardX = CachedGridL + GridLeftOffset + CachedPad + float(Col) * (CachedCardW + CachedPad);
    CardY = CachedGridT + CachedPad + float(RelRow) * (CachedCardH + CachedPad);
    if ( MX > CardX + CachedCardW || MY > CardY + CachedCardH )
        return -1;

    StartIdx = TopRow * NumCols;
    Pos = StartIdx + RelRow * NumCols + Col;
    if ( Pos >= 0 && Pos < VisibleMaps.Length )
        return Pos;
    return -1;
}

function bool InternalOnDraw(Canvas C)
{
    local float OldClipX, OldClipY;
    local byte OldStyle;
    local color OldColor;
    local font OldFont;
    local font TitleFont, MetaFont;
    local int FontX, OldVisRows;
    local float DummyW, TitleH, MetaH;
    local int StartIdx, EndIdx, i, RelIdx, Row, Col, MapIdx, Votes;
    local float CardX, CardY, InnerW, BorderThick, GridLeftOffset, MaxFitCardW;
    local bool bSel, bHov, bEnabled, bMyVote;
    local string MapName, MetaText, BadgeText;
    local float BW, TW, TH;
    local ResolvedPreview Prev;
    local float RX, RY, RightLimit, UpW, DownW;
    local int Ups, Downs, MyRating;
    local float RBadgeW, RBadgeH, RBadgeX, RBadgeY, RIconS;

    // Hidden in List view. In testing the grid still drew over the list after
    // SetVisibility(False), so check here; True skips the default drawing too.
    if ( !bVisible )
        return True;

    OldClipX = C.ClipX;
    OldClipY = C.ClipY;
    OldStyle = C.Style;
    OldColor = C.DrawColor;
    OldFont = C.Font;

    CachedGridL = ActualLeft();
    CachedGridT = ActualTop();
    CachedGridW = ActualWidth();
    CachedGridH = ActualHeight();

    if ( NumCols < 1 )
        NumCols = 3;

    C.Style = 5; // STY_Alpha
    C.SetClip((CachedGridL - C.OrgX) + CachedGridW, (CachedGridT - C.OrgY) + CachedGridH);

    // Outer container background & subtle border
    DrawSolidRect(C, CachedGridL, CachedGridT, CachedGridW, CachedGridH, 11, 14, 20, 238);
    DrawOutline(C, CachedGridL, CachedGridT, CachedGridW, CachedGridH, 1.0, 44, 53, 71, 255);

    FontX = Min(C.SizeX, int(float(C.SizeY) * 1.78));
    if ( NumCols >= 4 )
        TitleFont = GetSafeFont("UT2SmallFont", FontX);
    else
        TitleFont = GetSafeFont("UT2SmallHeaderFont", FontX);
    MetaFont = GetSafeFont("UT2SmallFont", FontX);

    if ( TitleFont == None )
        TitleFont = OldFont;
    if ( MetaFont == None )
        MetaFont = TitleFont;

    C.Font = TitleFont;
    C.TextSize("Ay", DummyW, TitleH);
    C.Font = MetaFont;
    C.TextSize("Ay", DummyW, MetaH);

    CachedPad = FMax(6.0, CachedGridW * 0.008);
    CachedInfoH = TitleH + MetaH + 14.0;
    CachedCardW = (CachedGridW - CachedPad * float(NumCols + 1)) / float(NumCols);

    // Cap card width so at least 2 full rows fit cleanly without slicing the second row
    MaxFitCardW = (((CachedGridH - CachedPad * 3.0) * 0.5) - CachedInfoH) * 2.0;
    if ( MaxFitCardW >= 220.0 && MaxFitCardW < CachedCardW )
        CachedCardW = MaxFitCardW;

    CachedThumbH = CachedCardW * 0.50;
    CachedCardH = CachedThumbH + CachedInfoH;
    GridLeftOffset = (CachedGridW - (CachedCardW * float(NumCols) + CachedPad * float(NumCols + 1))) * 0.5;
    if ( GridLeftOffset < 0.0 )
        GridLeftOffset = 0.0;

    OldVisRows = VisibleRows;
    VisibleRows = Max(1, int((CachedGridH - CachedPad) / (CachedCardH + CachedPad)));
    if ( VisibleRows != OldVisRows )
        SyncScrollBar();

    if ( Controller != None )
        HoveredPos = HitTest(Controller.MouseX, Controller.MouseY);
    else
        HoveredPos = -1;

    if ( VisibleMaps.Length == 0 )
    {
        C.Font = TitleFont;
        BadgeText = "No maps match your current filter.";
        C.TextSize(BadgeText, TW, TH);
        C.SetDrawColor(147, 160, 184, 255);
        C.SetPos(CachedGridL + (CachedGridW - TW) * 0.5, CachedGridT + (CachedGridH - TH) * 0.5);
        C.DrawTextClipped(BadgeText, False);
    }
    else
    {
        StartIdx = TopRow * NumCols;
        // Draw one extra row so partially visible cards at bottom clip cleanly
        EndIdx = Min(VisibleMaps.Length, StartIdx + (VisibleRows + 1) * NumCols);

        for ( i = StartIdx; i < EndIdx; i++ )
        {
            RelIdx = i - StartIdx;
            Row = RelIdx / NumCols;
            Col = RelIdx - Row * NumCols;

            CardX = CachedGridL + GridLeftOffset + CachedPad + float(Col) * (CachedCardW + CachedPad);
            CardY = CachedGridT + CachedPad + float(Row) * (CachedCardH + CachedPad);
            if ( CardY + CachedCardH > CachedGridT + CachedGridH + 1.0 )
                break;

            MapIdx = VisibleMaps[i];
            if ( MVRI == None || MapIdx < 0 || MapIdx >= MVRI.MapList.Length )
                continue;

            bSel = (i == SelectedPos);
            bHov = (i == HoveredPos);
            bEnabled = MVRI.MapList[MapIdx].bEnabled;
            Votes = GetMapVotes(MapIdx);
            bMyVote = (LocalVotedMapIndex == MapIdx && LocalVotedGameConfigIndex == GameConfigIndex);

            // Card background
            if ( bSel )
                DrawSolidRect(C, CardX, CardY, CachedCardW, CachedCardH, 28, 38, 56, 250);
            else if ( bHov )
                DrawSolidRect(C, CardX, CardY, CachedCardW, CachedCardH, 27, 34, 48, 245);
            else
                DrawSolidRect(C, CardX, CardY, CachedCardW, CachedCardH, 23, 28, 38, 240);

            // Thumbnail (2:1 exact aspect)
            InnerW = CachedCardW - 2.0;
            if ( MapIdx < Previews.Length && Previews[MapIdx].Tex != None )
            {
                Prev = Previews[MapIdx];
                if ( bEnabled )
                    C.SetDrawColor(255, 255, 255, 255);
                else
                    C.SetDrawColor(145, 145, 155, 255);
                C.SetPos(CardX + 1.0, CardY + 1.0);
                C.DrawTileClipped(Prev.Tex, InnerW, CachedThumbH, Prev.U, Prev.V, Prev.UL, Prev.VL);
            }

            if ( !bEnabled )
            {
                DrawSolidRect(C, CardX + 1.0, CardY + 1.0, InnerW, CachedThumbH, 8, 10, 14, 115);
                C.Font = MetaFont;
                DrawBadge(C, CardX + 6.0, CardY + 6.0, "COOLDOWN", 160, 48, 48, 225, 255, 235, 235);
            }

            if ( bMyVote )
            {
                C.Font = MetaFont;
                if ( Votes > 0 )
                    BadgeText = "YOUR VOTE (" $ string(Votes) $ ")";
                else
                    BadgeText = "YOUR VOTE";
                C.TextSize(BadgeText, TW, TH);
                BW = TW + 12.0;
                DrawBadge(C, CardX + CachedCardW - BW - 6.0, CardY + 6.0, BadgeText, 22, 163, 74, 235, 240, 255, 245);
            }
            else if ( Votes > 0 )
            {
                C.Font = MetaFont;
                if ( Votes == 1 )
                    BadgeText = "1 VOTE";
                else
                    BadgeText = string(Votes) $ " VOTES";
                C.TextSize(BadgeText, TW, TH);
                BW = TW + 12.0;
                DrawBadge(C, CardX + CachedCardW - BW - 6.0, CardY + 6.0, BadgeText, 59, 130, 246, 235, 255, 255, 255);
            }

            // Personal Like / Dislike badge in bottom-right of thumbnail (never overlaps top badges)
            MyRating = GetMyMapRating(MapIdx);
            if ( MyRating == 1 || MyRating == -1 )
            {
                RBadgeW = 24.0;
                RBadgeH = 22.0;
                RIconS = 14.0;
                RBadgeX = CardX + CachedCardW - RBadgeW - 6.0;
                RBadgeY = CardY + CachedThumbH - RBadgeH - 5.0;
                if ( MyRating == 1 )
                {
                    DrawSolidRect(C, RBadgeX, RBadgeY, RBadgeW, RBadgeH, 14, 78, 44, 235);
                    DrawOutline(C, RBadgeX, RBadgeY, RBadgeW, RBadgeH, 1.0, 74, 222, 128, 255);
                    C.SetDrawColor(110, 245, 160, 255);
                    C.SetPos(RBadgeX + (RBadgeW - RIconS) * 0.5, RBadgeY + (RBadgeH - RIconS) * 0.5);
                    C.DrawTileClipped(Texture'ThumbUpTex', RIconS, RIconS, 0, 0, Texture'ThumbUpTex'.USize, Texture'ThumbUpTex'.VSize);
                }
                else
                {
                    DrawSolidRect(C, RBadgeX, RBadgeY, RBadgeW, RBadgeH, 84, 22, 28, 230);
                    DrawOutline(C, RBadgeX, RBadgeY, RBadgeW, RBadgeH, 1.0, 248, 113, 113, 215);
                    C.SetDrawColor(255, 130, 130, 255);
                    C.SetPos(RBadgeX + (RBadgeW - RIconS) * 0.5, RBadgeY + (RBadgeH - RIconS) * 0.5);
                    C.DrawTileClipped(Texture'ThumbDownTex', RIconS, RIconS, 0, 0, Texture'ThumbDownTex'.USize, Texture'ThumbDownTex'.VSize);
                }
            }

            // Title line
            C.Font = TitleFont;
            MapName = TruncateToWidth(C, MVRI.MapList[MapIdx].MapName, CachedCardW - 14.0);
            if ( bEnabled )
                C.SetDrawColor(232, 238, 248, 255);
            else
                C.SetDrawColor(150, 160, 180, 255);
            C.SetPos(CardX + 7.0, CardY + CachedThumbH + 5.0);
            C.DrawTextClipped(MapName, False);

            // Metadata line: Played & Seq (+ Votes count on right if > 0)
            C.Font = MetaFont;
            MetaText = "Played: " $ string(MVRI.MapList[MapIdx].PlayCount) $ "   Seq: " $ string(MVRI.MapList[MapIdx].Sequence);
            C.SetDrawColor(147, 160, 184, 255);
            C.SetPos(CardX + 7.0, CardY + CachedThumbH + 8.0 + TitleH);
            C.DrawTextClipped(MetaText, False);
            C.TextSize(MetaText, TW, TH);
            RX = CardX + 7.0 + TW + 14.0;
            RY = CardY + CachedThumbH + 8.0 + TitleH;
            RightLimit = CardX + CachedCardW - 7.0;

            if ( Votes > 0 )
            {
                MetaText = string(Votes) $ "v";
                C.TextSize(MetaText, TW, TH);
                C.SetDrawColor(110, 175, 255, 255);
                C.SetPos(CardX + CachedCardW - TW - 7.0, RY);
                C.DrawTextClipped(MetaText, False);
                RightLimit -= TW + 10.0;
            }

            // Likes and dislikes after Played & Seq, if the server shows them
            // (MutSHMapVote.bShowRatingTotals) and there is room for both
            if ( RatingsHook != None && RatingsHook.bShowRatingTotals )
            {
                Ups = RatingsHook.GetMapUps(MapIdx);
                Downs = RatingsHook.GetMapDowns(MapIdx);
                C.TextSize(string(Ups), UpW, TH);
                C.TextSize(string(Downs), DownW, TH);
                if ( RX + 2.0 * (MetaH + 3.0) + UpW + DownW + 12.0 <= RightLimit )
                {
                    RX += DrawRatingCount(C, RX, RY, MetaH, Texture'ThumbUpTex', Ups, 74, 222, 128) + 12.0;
                    DrawRatingCount(C, RX, RY, MetaH, Texture'ThumbDownTex', Downs, 248, 113, 113);
                }
            }

            // Card border (Selected > Your Vote > Hovered > Personal Liked/Disliked > Default)
            BorderThick = 1.0;
            if ( bSel )
            {
                BorderThick = 2.0;
                DrawOutline(C, CardX, CardY, CachedCardW, CachedCardH, BorderThick, 79, 140, 255, 255);
            }
            else if ( bMyVote )
            {
                BorderThick = 2.0;
                DrawOutline(C, CardX, CardY, CachedCardW, CachedCardH, BorderThick, 34, 197, 94, 245);
            }
            else if ( bHov )
            {
                BorderThick = 1.5;
                DrawOutline(C, CardX, CardY, CachedCardW, CachedCardH, BorderThick, 100, 155, 245, 220);
            }
            else if ( MyRating == 1 )
            {
                BorderThick = 1.5;
                DrawOutline(C, CardX, CardY, CachedCardW, CachedCardH, BorderThick, 234, 179, 8, 185);
            }
            else if ( MyRating == -1 )
            {
                BorderThick = 1.0;
                DrawOutline(C, CardX, CardY, CachedCardW, CachedCardH, BorderThick, 190, 68, 78, 170);
            }
            else
            {
                DrawOutline(C, CardX, CardY, CachedCardW, CachedCardH, BorderThick, 44, 53, 71, 255);
            }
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
    local int HitPos;
    local float Now;

    if ( !bVisible )
        return False;
    if ( Controller == None )
        return True;

    HitPos = HitTest(Controller.MouseX, Controller.MouseY);
    if ( HitPos < 0 || HitPos >= VisibleMaps.Length )
        return True;

    Now = PlayerOwner().Level.TimeSeconds;
    if ( JustActivated(Now) )
        return True; // Release of a double-click that InternalOnDblClick already handled

    // Compare maps, not grid positions: the cards can re-sort between the two
    // clicks (for example on "Sort: Votes" when another player votes).
    if ( VisibleMaps[HitPos] == LastClickMap && (Now - LastClickTime) >= 0.0 && (Now - LastClickTime) <= 0.45 )
    {
        ActivateCard(HitPos, Now);
        return True;
    }

    SelectCard(HitPos, Now);
    return True;
}

// The GUI controller reports double-clicks through OnDblClick (stock lists and
// ladder buttons vote or play from there), and it may not pass the second click
// to OnClick (see GUIController.bIgnoreNextRelease). Vote from here as well.
// InternalOnClick still catches double-clicks the controller doesn't count,
// for example when the mouse moved between the two clicks.
function bool InternalOnDblClick(GUIComponent Sender)
{
    local int HitPos;
    local float Now;

    if ( !bVisible )
        return False;
    if ( Controller == None )
        return True;

    HitPos = HitTest(Controller.MouseX, Controller.MouseY);
    if ( HitPos < 0 || HitPos >= VisibleMaps.Length )
        return True;

    Now = PlayerOwner().Level.TimeSeconds;
    if ( JustActivated(Now) )
        return True; // InternalOnClick already voted for this double-click

    // The controller only checks that the mouse didn't move. Vote only if the
    // first click was on this same map; if the cards re-sorted in between,
    // just select the card that is under the mouse now.
    if ( VisibleMaps[HitPos] == LastClickMap )
        ActivateCard(HitPos, Now);
    else
    {
        SelectCard(HitPos, Now);
        LastClickMap = -1;
    }
    return True;
}

// Select a card after a single click, and remember it for double-click detection.
function SelectCard(int Pos, float Now)
{
    SelectedPos = Pos;
    LastClickMap = VisibleMaps[Pos];
    LastClickTime = Now;
    OnSelectionChanged(VisibleMaps[Pos]);
}

// Select a card and vote for it.
function ActivateCard(int Pos, float Now)
{
    local int MapIdx;

    MapIdx = VisibleMaps[Pos];
    SelectedPos = Pos;
    LastClickMap = -1;
    LastClickTime = 0.0;
    LastActivateTime = Now;
    OnSelectionChanged(MapIdx);
    OnCardDoubleClicked(MapIdx);
}

// True just after a double-click voted, while the controller may still report
// the same double-click through the other click handler.
function bool JustActivated(float Now)
{
    return (Now - LastActivateTime) >= 0.0 && (Now - LastActivateTime) <= 0.25;
}

function bool InternalOnKeyEvent(out byte Key, out byte State, float delta)
{
    // Hidden in List view: leave the keys (Enter, arrows, wheel) to the list
    if ( !bVisible )
        return False;
    if ( State == 3 )
    {
        if ( Key == 0xEC ) // IK_MouseWheelUp
        {
            ScrollRows(-1);
            return True;
        }
        if ( Key == 0xED ) // IK_MouseWheelDown
        {
            ScrollRows(1);
            return True;
        }
    }

    if ( State == 1 && VisibleMaps.Length > 0 )
    {
        if ( Key == 0x25 ) // Left
        {
            MoveSelection(-1);
            return True;
        }
        if ( Key == 0x27 ) // Right
        {
            MoveSelection(1);
            return True;
        }
        if ( Key == 0x26 ) // Up
        {
            MoveSelection(-NumCols);
            return True;
        }
        if ( Key == 0x28 ) // Down
        {
            MoveSelection(NumCols);
            return True;
        }
        if ( Key == 0x0D ) // Enter
        {
            if ( SelectedPos >= 0 && SelectedPos < VisibleMaps.Length )
                OnCardDoubleClicked(VisibleMaps[SelectedPos]);
            return True;
        }
    }

    return False;
}

function MoveSelection(int Delta)
{
    if ( VisibleMaps.Length == 0 )
        return;

    if ( SelectedPos < 0 )
        SelectedPos = 0;
    else
        SelectedPos = Clamp(SelectedPos + Delta, 0, VisibleMaps.Length - 1);

    EnsureSelectedVisible();
    OnSelectionChanged(VisibleMaps[SelectedPos]);
}

// Scroll just enough to bring the selected card's row into view.
function EnsureSelectedVisible()
{
    local int Row;

    if ( SelectedPos < 0 || SelectedPos >= VisibleMaps.Length )
        return;

    Row = SelectedPos / Max(1, NumCols);
    if ( Row < TopRow )
        TopRow = Row;
    else if ( Row >= TopRow + Max(1, VisibleRows) )
        TopRow = Row - Max(1, VisibleRows) + 1;

    SyncScrollBar();
}

defaultproperties
{
    LocalVotedMapIndex=-1
    LocalVotedGameConfigIndex=-1
    NumCols=3
    VisibleRows=2
    SelectedPos=-1
    HoveredPos=-1
    LastClickMap=-1
    LastActivateTime=-10.000000
    bAcceptsInput=True
    bTabStop=True
    bBoundToParent=True
    bScaleToParent=True
}
