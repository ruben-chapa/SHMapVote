class SHMapVoteServerActor extends Info;

var bool bRegistered;

// Puts the packages players need on the download list, as ServerPackages
// lines in UT2004.ini would, so admins don't edit those lines on each update.
// This only works while the game starts up, which is when ServerActors spawn.
event PreBeginPlay()
{
    local SHMapVoteSettings Settings;
    local array<string> Pkgs;
    local string Pkg, Added;
    local int i, j, Dot;

    Super.PreBeginPlay();

    if ( Level.NetMode == NM_Client )
        return;

    // SHMapPackBase first: this package and the preview packs depend on it.
    // This package goes by its own name, so no version number here.
    Pkgs[0] = "SHMapPackBase";
    Pkgs[1] = string(Class.Outer.Name);
    Settings = class'SHMapVoteSettings'.static.Get();
    for ( i = 0; i < Settings.PreviewPacks.Length; i++ )
    {
        // "SHMapPack_Bow_v2.BowPreviewPack" -> SHMapPack_Bow_v2
        Pkg = Settings.PreviewPacks[i];
        Dot = InStr(Pkg, ".");
        if ( Dot >= 0 )
            Pkg = Left(Pkg, Dot);
        while ( Left(Pkg, 1) == " " )
            Pkg = Mid(Pkg, 1);
        while ( Right(Pkg, 1) == " " )
            Pkg = Left(Pkg, Len(Pkg) - 1);
        if ( Pkg == "" )
            continue;
        for ( j = 0; j < Pkgs.Length; j++ )
        {
            if ( Pkgs[j] ~= Pkg )
                break;
        }
        if ( j == Pkgs.Length )
            Pkgs[j] = Pkg;
    }

    for ( i = 0; i < Pkgs.Length; i++ )
    {
        AddToPackageMap(Pkgs[i]);
        if ( Added != "" )
            Added $= ", ";
        Added $= Pkgs[i];
    }
    Log("asked the engine to add to the download list: " $ Added, 'SHMapVote');
}

event PostBeginPlay()
{
    Super.PostBeginPlay();

    if ( Level.NetMode == NM_Client )
        return;

    TryRegisterMutator();
    if ( !bRegistered )
        SetTimer(0.25, True);
}

event Timer()
{
    TryRegisterMutator();
    if ( bRegistered )
        SetTimer(0.0, False);
}

function TryRegisterMutator()
{
    local MutSHMapVote Existing;

    if ( bRegistered || Level.Game == None || Level.Game.BaseMutator == None )
        return;

    foreach DynamicActors(class'MutSHMapVote', Existing)
    {
        bRegistered = True;
        return;
    }

    Level.Game.AddMutator(string(Class.Outer.Name) $ ".MutSHMapVote", False);
    foreach DynamicActors(class'MutSHMapVote', Existing)
    {
        bRegistered = True;
        Log("SHMapVote: ServerActor registered MutSHMapVote", 'SHMapVote');
        return;
    }
}
