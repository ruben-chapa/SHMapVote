// Map vote window settings that each player keeps in their own User.ini.
class SHMapVoteClientPrefs extends Object
    config(User);

var config bool bListView; // Show the text list instead of the picture cards

defaultproperties
{
    bListView=False
}
