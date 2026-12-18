class SHMapVoteBroadcastHandler extends BroadcastHandler;

var MutSHMapVote ParentMut;

static function string TrimWhitespace(string S)
{
    while ( Len(S) > 0 && Left(S, 1) == " " )
        S = Mid(S, 1);
    while ( Len(S) > 0 && Right(S, 1) == " " )
        S = Left(S, Len(S) - 1);
    return S;
}

function bool AcceptBroadcastText(PlayerController Receiver, PlayerReplicationInfo SenderPRI, out string Msg, optional name Type)
{
    local string Trimmed;

    if ( ParentMut != None && SenderPRI != None && Receiver != None )
    {
        Trimmed = TrimWhitespace(Msg);
        if ( Trimmed ~= "!like" )
        {
            if ( Receiver.PlayerReplicationInfo == SenderPRI )
                ParentMut.SubmitPlayerRating(Receiver, 1);
            return False;
        }
        if ( Trimmed ~= "!dislike" )
        {
            if ( Receiver.PlayerReplicationInfo == SenderPRI )
                ParentMut.SubmitPlayerRating(Receiver, -1);
            return False;
        }
    }

    return Super.AcceptBroadcastText(Receiver, SenderPRI, Msg, Type);
}
