#pragma semicolon 1

#include <sourcemod>
#undef REQUIRE_PLUGIN
#include <mapchooser>
#include <warmod>
#define REQUIRE_PLUGIN

#pragma newdecls required

#define PLUGIN_VERSION "1.0"

ConVar g_cvEndMatchVoteMap;
ConVar g_cvShowInfo;

public Plugin myinfo =
{
    name        = "WarMod Manager - End Map Vote",
    author      = "@kam.mouh",
    description = "WarMod End of Match Map Vote System",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/kam19m"
};

public void OnPluginStart()
{
    g_cvEndMatchVoteMap = CreateConVar("wm_endmatch_votemap", "1", "Start vote for the next map at the end of a match.", FCVAR_NONE, true, 0.0, true, 1.0);
    
    AutoExecConfig(true, "warmod_manager_endmapvote");
}

public void OnAllPluginsLoaded()
{
    g_cvShowInfo = FindConVar("wm_show_info");
}

public int OnEndMatch()
{
    if (g_cvEndMatchVoteMap.BoolValue && LibraryExists("mapchooser"))
    {
        if (g_cvShowInfo != null)
        {
            g_cvShowInfo.IntValue = 0;
        }
        
        CreateTimer(6.0, Timer_StartMapChooserVote, _, TIMER_FLAG_NO_MAPCHANGE);
    }
    
    return 0;
}

public Action Timer_StartMapChooserVote(Handle timer)
{
    if (CanMapChooserStartVote())
    {
        InitiateMapChooserVote(MapChange_Instant);
    }
    
    return Plugin_Stop;
}
