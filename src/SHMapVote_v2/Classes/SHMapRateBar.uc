class SHMapRateBar extends GUIComponent;

#exec TEXTURE IMPORT NAME=ThumbUpTex GROUP=UI FILE=Textures\ThumbUpIcon.dds MIPS=OFF ALPHA=1 DXT=5 LODSET=LODSET_Interface
#exec TEXTURE IMPORT NAME=ThumbDownTex GROUP=UI FILE=Textures\ThumbDownIcon.dds MIPS=OFF ALPHA=1 DXT=5 LODSET=LODSET_Interface

var string MapName;
var int CurrentVote; // 0=none, 1=like, -1=dislike
var bool bSelectedMap; // rating a map picked in the window, not the current map

var Texture PreviewTex;
var int PrevU, PrevV, PrevUL, PrevVL;

var float LikeX, LikeY, LikeW, LikeH;
var float DislikeX, DislikeY, DislikeW, DislikeH;
var int HoveredBtn; // 0=none, 1=like, -1=dislike

delegate OnRateSelected(int VoteVal);

function InitComponent(GUIController MyController, GUIComponent MyOwner)
{
    Super.InitComponent(MyController, MyOwner);
    OnDraw = InternalOnDraw;
    OnClick = InternalOnClick;
}

// bInSelected: InMapName is a map selected in the window, not the one being played
function SetMapInfo(string InMapName, int InVote, optional bool bInSelected)
{
    MapName = InMapName;
    CurrentVote = InVote;
    bSelectedMap = bInSelected;
}

function SetMapPreview(Texture Tex, int U, int V, int UL, int VL)
{
    PreviewTex = Tex;
    PrevU = U;
    PrevV = V;
    PrevUL = UL;
    PrevVL = VL;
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
    C.DrawTileClipped(Texture'SHMapVote_v2.UI.WhiteTex', W, H, 0, 0, 8, 8);
}

function DrawOutline(Canvas C, float X, float Y, float W, float H, float Thick, byte R, byte G, byte B, byte A)
{
    DrawSolidRect(C, X, Y, W, Thick, R, G, B, A);
    DrawSolidRect(C, X, Y + H - Thick, W, Thick, R, G, B, A);
    DrawSolidRect(C, X, Y, Thick, H, R, G, B, A);
    DrawSolidRect(C, X + W - Thick, Y, Thick, H, R, G, B, A);
}

function int HitTestBtn(float MX, float MY)
{
    if ( MX >= LikeX && MX <= LikeX + LikeW && MY >= LikeY && MY <= LikeY + LikeH )
        return 1;
    if ( MX >= DislikeX && MX <= DislikeX + DislikeW && MY >= DislikeY && MY <= DislikeY + DislikeH )
        return -1;
    return 0;
}

function DrawPillButton(
    Canvas C,
    float X,
    float Y,
    float W,
    float H,
    Texture IconTex,
    string Label,
    bool bSelected,
    bool bHovered,
    bool bIsLike,
    font BtnFont
)
{
    local float IconSize, TW, TH, TotalW, StartX, TextY, BrdThick;
    local byte FillR, FillG, FillB, FillA;
    local byte BrdR, BrdG, BrdB, BrdA;
    local byte IcoR, IcoG, IcoB;
    local byte TxtR, TxtG, TxtB;

    if ( bSelected )
    {
        if ( bIsLike )
        {
            FillR = 22; FillG = 163; FillB = 74; FillA = 250;
            BrdR = 134; BrdG = 239; BrdB = 172; BrdA = 255;
        }
        else
        {
            FillR = 220; FillG = 38; FillB = 38; FillA = 250;
            BrdR = 252; BrdG = 165; BrdB = 165; BrdA = 255;
        }
        BrdThick = 2.0;
        IcoR = 255; IcoG = 255; IcoB = 255;
        TxtR = 255; TxtG = 255; TxtB = 255;
    }
    else if ( bHovered )
    {
        if ( bIsLike )
        {
            FillR = 26; FillG = 62; FillB = 46; FillA = 248;
            BrdR = 74; BrdG = 222; BrdB = 128; BrdA = 255;
            IcoR = 110; IcoG = 245; IcoB = 160;
            TxtR = 225; TxtG = 255; TxtB = 235;
        }
        else
        {
            FillR = 66; FillG = 28; FillB = 34; FillA = 248;
            BrdR = 248; BrdG = 113; BrdB = 113; BrdA = 255;
            IcoR = 255; IcoG = 130; IcoB = 130;
            TxtR = 255; TxtG = 228; TxtB = 228;
        }
        BrdThick = 2.0;
    }
    else
    {
        FillR = 24; FillG = 32; FillB = 46; FillA = 245;
        if ( bIsLike )
        {
            BrdR = 34; BrdG = 197; BrdB = 94; BrdA = 190;
            IcoR = 74; IcoG = 222; IcoB = 128;
            TxtR = 215; TxtG = 242; TxtB = 225;
        }
        else
        {
            BrdR = 239; BrdG = 68; BrdB = 68; BrdA = 190;
            IcoR = 248; IcoG = 113; IcoB = 113;
            TxtR = 245; TxtG = 215; TxtB = 215;
        }
        BrdThick = 1.5;
    }

    DrawSolidRect(C, X, Y, W, H, FillR, FillG, FillB, FillA);
    DrawOutline(C, X, Y, W, H, BrdThick, BrdR, BrdG, BrdB, BrdA);

    IconSize = FClamp(H * 0.56, 18.0, 30.0);
    C.Font = BtnFont;
    C.TextSize(Label, TW, TH);

    TotalW = IconSize + 9.0 + TW;
    StartX = X + (W - TotalW) * 0.5;
    if ( StartX < X + 8.0 )
        StartX = X + 8.0;

    if ( IconTex != None )
    {
        C.SetDrawColor(IcoR, IcoG, IcoB, 255);
        C.SetPos(StartX, Y + (H - IconSize) * 0.5);
        C.DrawTileClipped(IconTex, IconSize, IconSize, 0, 0, IconTex.USize, IconTex.VSize);
    }

    TextY = Y + (H - TH) * 0.5;
    C.SetDrawColor(TxtR, TxtG, TxtB, 255);
    C.SetPos(StartX + IconSize + 9.0, TextY);
    C.DrawTextClipped(Label, False);
}

function bool InternalOnDraw(Canvas C)
{
    local float OldClipX, OldClipY;
    local byte OldStyle;
    local color OldColor;
    local font OldFont, HeadFont, SubFont, BtnFont;
    local float L, T, W, H;
    local int FontX;
    local float TextLeft, ThumbH, ThumbW, BtnGap, RightPad;
    local float PrefixW, PrefixH, SubW, SubH, MaxTextW, LineGap, BlockH, BlockY;
    local string PrefixText, ShownMap, SubText, LikeLbl, DislikeLbl;
    local byte AccR, AccG, AccB;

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

    // Accent strip color responds cleanly to current rating
    if ( CurrentVote == 1 )
    {
        AccR = 34; AccG = 197; AccB = 94;
        DrawSolidRect(C, L, T, W, H, 18, 32, 30, 245);
        DrawOutline(C, L, T, W, H, 1.0, 38, 120, 74, 240);
    }
    else if ( CurrentVote == -1 )
    {
        AccR = 239; AccG = 68; AccB = 68;
        DrawSolidRect(C, L, T, W, H, 34, 20, 26, 245);
        DrawOutline(C, L, T, W, H, 1.0, 140, 48, 56, 240);
    }
    else
    {
        AccR = 59; AccG = 130; AccB = 246;
        DrawSolidRect(C, L, T, W, H, 20, 28, 43, 245);
        DrawOutline(C, L, T, W, H, 1.0, 56, 86, 138, 255);
    }
    DrawSolidRect(C, L, T, 5.0, H, AccR, AccG, AccB, 255);

    FontX = Min(C.SizeX, int(float(C.SizeY) * 1.78));
    HeadFont = GetSafeFont("UT2SmallHeaderFont", FontX);
    SubFont = GetSafeFont("UT2SmallFont", FontX);
    BtnFont = GetSafeFont("UT2SmallHeaderFont", FontX);
    if ( HeadFont == None ) HeadFont = OldFont;
    if ( SubFont == None ) SubFont = HeadFont;
    if ( BtnFont == None ) BtnFont = HeadFont;

    // Button geometry on right side
    RightPad = 14.0;
    BtnGap = 10.0;
    LikeH = FMax(28.0, H - 14.0);
    DislikeH = LikeH;
    LikeW = FClamp(W * 0.140, 142.0, 215.0);
    DislikeW = FClamp(W * 0.155, 156.0, 235.0);

    DislikeX = L + W - RightPad - DislikeW;
    DislikeY = T + (H - DislikeH) * 0.5;
    LikeX = DislikeX - BtnGap - LikeW;
    LikeY = DislikeY;

    if ( Controller != None )
        HoveredBtn = HitTestBtn(Controller.MouseX, Controller.MouseY);
    else
        HoveredBtn = 0;

    if ( CurrentVote == 1 )
        LikeLbl = "LIKED";
    else
        LikeLbl = "LIKE";

    if ( CurrentVote == -1 )
        DislikeLbl = "DISLIKED";
    else
        DislikeLbl = "DISLIKE";

    DrawPillButton(C, LikeX, LikeY, LikeW, LikeH, Texture'ThumbUpTex', LikeLbl, (CurrentVote == 1), (HoveredBtn == 1), True, BtnFont);
    DrawPillButton(C, DislikeX, DislikeY, DislikeW, DislikeH, Texture'ThumbDownTex', DislikeLbl, (CurrentVote == -1), (HoveredBtn == -1), False, BtnFont);

    // Optional mini preview thumbnail of the rated map on left
    TextLeft = L + 16.0;
    if ( PreviewTex != None )
    {
        ThumbH = FMax(24.0, H - 12.0);
        ThumbW = ThumbH * 2.0;
        DrawSolidRect(C, TextLeft - 1.0, T + (H - ThumbH) * 0.5 - 1.0, ThumbW + 2.0, ThumbH + 2.0, 56, 70, 96, 255);
        C.SetDrawColor(255, 255, 255, 255);
        C.SetPos(TextLeft, T + (H - ThumbH) * 0.5);
        C.DrawTileClipped(PreviewTex, ThumbW, ThumbH, PrevU, PrevV, PrevUL, PrevVL);
        TextLeft += ThumbW + 14.0;
    }

    MaxTextW = FMax(60.0, LikeX - TextLeft - 16.0);

    if ( MapName != "" && bSelectedMap )
    {
        PrefixText = "RATE MAP: ";
        ShownMap = MapName;
    }
    else if ( MapName != "" )
    {
        PrefixText = "RATE CURRENT MAP: ";
        ShownMap = MapName;
    }
    else
    {
        PrefixText = "RATE THIS MAP";
        ShownMap = "";
    }

    C.Font = HeadFont;
    C.TextSize(PrefixText, PrefixW, PrefixH);
    if ( ShownMap != "" )
        ShownMap = TruncateToWidth(C, ShownMap, FMax(32.0, MaxTextW - PrefixW));

    // !like and !dislike in chat rate only the current map
    if ( bSelectedMap )
    {
        if ( CurrentVote == 1 )
            SubText = "You gave this map a Thumbs Up. Double-click it to vote for it as the next map.";
        else if ( CurrentVote == -1 )
            SubText = "You gave this map a Thumbs Down. Double-click it to vote for it as the next map.";
        else
            SubText = "Click a thumb to rate this map. Double-click it to vote for it as the next map.";
    }
    else if ( CurrentVote == 1 )
        SubText = "You gave this map a Thumbs Up - click DISLIKE or type !dislike to switch";
    else if ( CurrentVote == -1 )
        SubText = "You gave this map a Thumbs Down - click LIKE or type !like to switch";
    else
        SubText = "Enjoying this map? Click a thumb on the right or type !like / !dislike in chat";

    C.Font = SubFont;
    SubText = TruncateToWidth(C, SubText, MaxTextW);
    C.TextSize(SubText, SubW, SubH);

    LineGap = 4.0;
    BlockH = PrefixH + LineGap + SubH;
    BlockY = T + (H - BlockH) * 0.5;

    // Headline
    C.Font = HeadFont;
    if ( CurrentVote == 1 )
        C.SetDrawColor(110, 245, 160, 255);
    else if ( CurrentVote == -1 )
        C.SetDrawColor(252, 130, 130, 255);
    else
        C.SetDrawColor(125, 185, 255, 255);
    C.SetPos(TextLeft, BlockY);
    C.DrawTextClipped(PrefixText, False);

    if ( ShownMap != "" )
    {
        C.SetDrawColor(245, 248, 255, 255);
        C.SetPos(TextLeft + PrefixW, BlockY);
        C.DrawTextClipped(ShownMap, False);
    }

    // Subtitle
    C.Font = SubFont;
    C.SetDrawColor(180, 195, 218, 255);
    C.SetPos(TextLeft, BlockY + PrefixH + LineGap);
    C.DrawTextClipped(SubText, False);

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

    if ( Controller == None )
        return True;

    Hit = HitTestBtn(Controller.MouseX, Controller.MouseY);
    if ( Hit != 0 )
        OnRateSelected(Hit);
    return True;
}

defaultproperties
{
    bAcceptsInput=True
    bBoundToParent=True
    bScaleToParent=True
}
