// Map vote window settings that each player keeps in their own User.ini.
class SHMapVoteClientPrefs extends Object
    config(User);

var config bool bListView;           // Show the text list instead of the picture cards
var config int CardSortMode;         // Cards view's Sort button (SHMapVotingPage.SortMode)
var config int ListSortColumn;       // List view's sort column (the heading last clicked)
var config bool bListSortDescending; // ... and its direction

defaultproperties
{
    bListView=False
    CardSortMode=0
    ListSortColumn=0
    bListSortDescending=False
}
