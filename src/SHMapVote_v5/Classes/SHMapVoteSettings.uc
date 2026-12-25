// Server settings, in [Settings SHMapVoteSettings] in System/SHMapVote.ini.
// A PerObjectConfig section has no package name in it, so the settings carry
// over when the code package gets a new name (SHMapVote_v4, v5, ...).
class SHMapVoteSettings extends Object
    config(SHMapVote)
    PerObjectConfig;

var config array<string> PreviewPacks;
var config int DefaultColumns;
var config bool bAutoFocusSearch;
// Show players each map's like and dislike totals (List view columns, card
// counts, Sort: Likes). Off by default, so ratings don't bias map votes; when
// off, the server never sends the totals to players.
var config bool bShowRatingTotals;

var SHMapVoteSettings Instance; // the one settings object, see Get

// The settings, made once and shared: a second new() with the same name would
// replace the object in place.
static function SHMapVoteSettings Get()
{
    local SHMapVoteSettings S;

    if ( default.Instance == None )
    {
        S = new(None, "Settings") class'SHMapVoteSettings';
        if ( S.PreviewPacks.Length == 0 )
            S.PreviewPacks[0] = "SHMapPack_Bow_v2.BowPreviewPack";
        if ( S.DefaultColumns != 3 && S.DefaultColumns != 4 )
            S.DefaultColumns = 3;
        default.Instance = S;
    }
    return default.Instance;
}

defaultproperties
{
    PreviewPacks(0)="SHMapPack_Bow_v2.BowPreviewPack"
    DefaultColumns=3
    bAutoFocusSearch=True
    bShowRatingTotals=False
}
