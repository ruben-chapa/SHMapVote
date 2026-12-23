class SHMapVoteBroadcastHandler extends BroadcastHandler;

var MutSHMapVote ParentMut;
var bool bSawChat;
var PlayerReplicationInfo NearMissPRI;
var float NearMissTime;

static function string TrimWhitespace(string S)
{
    while ( Len(S) > 0 && Left(S, 1) == " " )
        S = Mid(S, 1);
    while ( Len(S) > 0 && Right(S, 1) == " " )
        S = Left(S, Len(S) - 1);
    return S;
}

// Player text for the server log: control characters (line breaks, color codes)
// become '?' and it is cut at 80 characters, so chat can't fake or pad log lines.
static function string LogSafe(string S)
{
    local int i;
    local string C, Out;

    for ( i = 0; i < Len(S) && i < 80; i++ )
    {
        C = Mid(S, i, 1);
        if ( Asc(C) < 32 )
            Out $= "?";
        else
            Out $= C;
    }
    if ( Len(S) > 80 )
        Out $= "...";
    return Out;
}

function bool AcceptBroadcastText(PlayerController Receiver, PlayerReplicationInfo SenderPRI, out string Msg, optional name Type)
{
    local string Trimmed;

    if ( ParentMut != None && SenderPRI != None && Receiver != None )
    {
        if ( !bSawChat )
        {
            bSawChat = True;
            Log("player chat reaches the !like/!dislike handler (first line this map, type " $ Type $ ")", 'SHMapVote');
        }

        Trimmed = TrimWhitespace(Msg);
        if ( Trimmed ~= "!like" )
        {
            if ( Receiver.PlayerReplicationInfo == SenderPRI )
            {
                Log("chat !like from " $ LogSafe(SenderPRI.PlayerName), 'SHMapVote');
                ParentMut.SubmitPlayerRating(Receiver, 1);
            }
            return False;
        }
        if ( Trimmed ~= "!dislike" )
        {
            if ( Receiver.PlayerReplicationInfo == SenderPRI )
            {
                Log("chat !dislike from " $ LogSafe(SenderPRI.PlayerName), 'SHMapVote');
                ParentMut.SubmitPlayerRating(Receiver, -1);
            }
            return False;
        }

        // Has !like / !dislike in it but isn't exactly that, e.g. because a handler before this one
        // changed the text. Logged once per line (this can run more than once per receiver).
        if ( Receiver.PlayerReplicationInfo == SenderPRI && (InStr(Caps(Msg), "!LIKE") != -1 || InStr(Caps(Msg), "!DISLIKE") != -1)
            && !(SenderPRI == NearMissPRI && Level.TimeSeconds == NearMissTime) )
        {
            NearMissPRI = SenderPRI;
            NearMissTime = Level.TimeSeconds;
            Log("chat line from " $ LogSafe(SenderPRI.PlayerName) $ " is not exactly !like/!dislike: [" $ LogSafe(Msg) $ "] (" $ Len(Msg) $ " chars)", 'SHMapVote');
        }
    }

    return Super.AcceptBroadcastText(Receiver, SenderPRI, Msg, Type);
}

// This handler sits in the middle of the chain. Link the handler before it to the
// one after it, so the rest of the chain isn't lost when the engine clears
// references to this destroyed actor.
event Destroyed()
{
    local BroadcastHandler BH;
    local int i;

    if ( Level != None && Level.Game != None )
    {
        for ( BH = Level.Game.BroadcastHandler; BH != None && i < 32; BH = BH.NextBroadcastHandler )
        {
            i++;
            if ( BH.NextBroadcastHandler == self )
            {
                BH.NextBroadcastHandler = NextBroadcastHandler;
                break;
            }
        }
    }
    Super.Destroyed();
}
