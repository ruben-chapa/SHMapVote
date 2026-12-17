class SHTestMapListLoader extends MapListLoader
    config;

var config array<string> TestMaps;

function LoadMapList(xVotingHandler VotingHandler)
{
    local int i;

    for ( i = 0; i < TestMaps.Length; i++ )
    {
        if ( TestMaps[i] != "" )
            VotingHandler.AddMap(TestMaps[i], "", "");
    }
}
