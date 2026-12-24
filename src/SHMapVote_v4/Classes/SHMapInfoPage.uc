// The map info window that List view's right-click "View Screenshot and
// Description" opens. xVoting's own window draws "No Preview Available"
// outside its picture frame (the label isn't laid out with the picture), and
// a map the player hasn't downloaded has no screenshot. So when the map has
// no screenshot of its own, show its card picture inside the frame, or the
// cards' "no preview" picture. For a map the player doesn't have, skip
// xVoting's lookup, which writes warnings to the player's log.
class SHMapInfoPage extends MapInfoPage;

var Texture NoPreviewImage;

function ReadMapInfo(string MapName)
{
    local string ShortName;

    // Whole-image drawing unless a card picture is used below
    i_MapImage.X1 = -1;
    i_MapImage.Y1 = -1;
    i_MapImage.X2 = -1;
    i_MapImage.Y2 = -1;

    if ( !Controller.bCurMenuInitialized )
        return;
    ShortName = StripMapName(MapName);

    if ( ShortName == "" || FindCacheRecordIndex(ShortName) == -1 )
    {
        // No map (a right-click on an empty list) or one the player doesn't
        // have: xVoting's ReadMapInfo would leave its placeholder text, or read
        // Maps[-1] (one log warning per field), so fill in what is known here.
        sb_Main.Caption = ShortName;
        i_MapImage.Image = None;
        l_MapPlayers.Caption = "";
        l_MapAuthor.Caption = "";
        lb_MapDesc.SetContent(MessageNoInfo);
    }
    else
        Super.ReadMapInfo(MapName);

    if ( i_MapImage.Image == None )
        ShowCardPicture(ShortName);
}

function ShowCardPicture(string MapName)
{
    local SHMapVotingPage VotePage;
    local Texture Tex;
    local int U, V, UL, VL;

    VotePage = SHMapVotingPage(Controller.FindMenuByClass(class'SHMapVotingPage'));
    if ( VotePage != None && VotePage.g_MapGrid != None
        && VotePage.g_MapGrid.GetPreviewForMapName(MapName, Tex, U, V, UL, VL) )
    {
        // The card picture is part of a larger texture
        i_MapImage.Image = Tex;
        i_MapImage.X1 = U;
        i_MapImage.Y1 = V;
        i_MapImage.X2 = U + UL;
        i_MapImage.Y2 = V + VL;
    }
    else
        i_MapImage.Image = NoPreviewImage;

    l_NoPreview.SetVisibility(i_MapImage.Image == None);
    i_MapImage.SetVisibility(i_MapImage.Image != None);
}

defaultproperties
{
    NoPreviewImage=Texture'SHMapVote_v4.UI.NoPreviewTex'
}
