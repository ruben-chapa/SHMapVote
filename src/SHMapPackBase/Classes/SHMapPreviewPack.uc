class SHMapPreviewPack extends Object
    abstract;

struct SHPreviewEntry
{
    var string MapName;
    var int AtlasIdx;
    var int U;
    var int V;
    var int UL;
    var int VL;
};

var array<Texture> Atlases;
var array<SHPreviewEntry> Entries;
