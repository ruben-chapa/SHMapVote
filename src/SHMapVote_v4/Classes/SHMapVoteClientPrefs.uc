// Map vote window settings that each player keeps in their own User.ini, in
// [Prefs SHMapVoteClientPrefs]. A PerObjectConfig section has no package name
// in it, so the choices carry over when the code package gets a new name.
class SHMapVoteClientPrefs extends Object
    config(User)
    PerObjectConfig;

var config bool bListView;           // Show the text list instead of the picture cards
var config int CardSortMode;         // Cards view's Sort button (SHMapVotingPage.SortMode)
var config int ListSortColumn;       // List view's sort column (the heading last clicked)
var config bool bListSortDescending; // ... and its direction

var SHMapVoteClientPrefs Instance; // the one prefs object, see Get

// The prefs, made once and shared: a second new() with the same name would
// replace the object in place.
static function SHMapVoteClientPrefs Get()
{
    if ( default.Instance == None )
        default.Instance = new(None, "Prefs") class'SHMapVoteClientPrefs';
    return default.Instance;
}

defaultproperties
{
    bListView=False
    CardSortMode=0
    ListSortColumn=0
    bListSortDescending=False
}
