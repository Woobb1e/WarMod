#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#undef REQUIRE_PLUGIN
#include <warmod>

#define PLUGIN_VERSION "1.0.0"

public Plugin myinfo = 
{
    name        = "WarMod Manager - Auto Map Reset",
    author      = "insta: @kam.mouh",
    description = "Automatically resets the server map to the default map when the server is empty",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/kam19m"
};

ConVar g_cvEnable;
ConVar g_cvDefaultMap;
ConVar g_cvDelay;
ConVar g_cvIgnoreBots;
ConVar g_cvCancelMatch;

Handle g_hResetTimer = null;
int g_iTimeRemaining = 0;
bool g_bMatchLive = false;

public void OnPluginStart()
{
    g_cvEnable = CreateConVar("wm_autoreset_enable", "1", "Enable/disable auto map reset when the server is empty.", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvDefaultMap = CreateConVar("wm_autoreset_map", "aim_ak", "Default map to switch to when the server becomes empty.", FCVAR_NONE);
    g_cvDelay = CreateConVar("wm_autoreset_delay", "60.0", "Delay in seconds before resetting the map.", FCVAR_NONE, true, 5.0, true, 600.0);
    g_cvIgnoreBots = CreateConVar("wm_autoreset_ignore_bots", "1", "Ignore bots and SourceTV when counting players.", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvCancelMatch = CreateConVar("wm_autoreset_cancel_match", "1", "Cancel ongoing WarMod match before changing map if empty.", FCVAR_NONE, true, 0.0, true, 1.0);

    // Own plugin config, auto-created at cfg/sourcemod/warmod_manager_autoreset.cfg
    AutoExecConfig(true, "warmod_manager_autoreset");

    g_cvEnable.AddChangeHook(OnConVarChanged);
    g_cvDefaultMap.AddChangeHook(OnConVarChanged);

}

public void OnConVarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (convar == g_cvEnable && !g_cvEnable.BoolValue)
    {
        CancelResetTimer();
    }
}

public void OnMapStart()
{
    CancelResetTimer();
    g_bMatchLive = false;

    CreateTimer(15.0, Timer_PostMapStartCheck, _, TIMER_FLAG_NO_MAPCHANGE);
}

public void OnMapEnd()
{
    CancelResetTimer();
    g_bMatchLive = false;
}

public Action Timer_PostMapStartCheck(Handle timer)
{
    CheckEmptyServer();
    return Plugin_Stop;
}

public void OnClientPutInServer(int client)
{
    if (IsFakeClient(client))
    {
        return;
    }

    if (g_hResetTimer != null)
    {
        PrintToServer("[WarMod] Reset cancelled: player %N connected.", client);
        CancelResetTimer();
    }
}

public void OnClientDisconnect_Post(int client)
{
    CheckEmptyServer();
}

public void OnLiveOn3()
{
    g_bMatchLive = true;
}

public void Warmod_OnLiveStarting()
{
    g_bMatchLive = true;
}

public void OnEndMatch()
{
    g_bMatchLive = false;
    CheckEmptyServer();
}

public void Warmod_OnMatchCancelled()
{
    g_bMatchLive = false;
    CheckEmptyServer();
}

public void Warmod_OnWarmup()
{
    g_bMatchLive = false;
}

void CheckEmptyServer()
{
    if (!g_cvEnable.BoolValue)
    {
        return;
    }

    int humanCount = GetHumanClientCount();
    if (humanCount > 0)
    {
        CancelResetTimer();
        return;
    }

    char currentMap[64], defaultMap[64];
    GetCurrentMap(currentMap, sizeof(currentMap));
    GetMapDisplayName(currentMap, currentMap, sizeof(currentMap));

    g_cvDefaultMap.GetString(defaultMap, sizeof(defaultMap));

    if (StrEqual(currentMap, defaultMap, false))
    {
        CancelResetTimer();
        return;
    }

    if (!IsMapValid(defaultMap))
    {
        LogError("[WarMod] Auto-reset cancelled: default map '%s' is invalid.", defaultMap);
        CancelResetTimer();
        return;
    }

    if (g_hResetTimer == null)
    {
        g_iTimeRemaining = RoundToNearest(g_cvDelay.FloatValue);
        g_hResetTimer = CreateTimer(1.0, Timer_Countdown, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
        PrintToServer("[WarMod] Server is empty. Changing to '%s' in %d seconds.", defaultMap, g_iTimeRemaining);
    }
}

public Action Timer_Countdown(Handle timer)
{
    if (GetHumanClientCount() > 0)
    {
        PrintToServer("[WarMod] Reset cancelled: a player joined.");
        g_hResetTimer = null;
        return Plugin_Stop;
    }

    g_iTimeRemaining--;

    if (g_iTimeRemaining <= 0)
    {
        g_hResetTimer = null;
        ExecuteMapReset();
        return Plugin_Stop;
    }

    if (g_iTimeRemaining % 15 == 0 || g_iTimeRemaining <= 5)
    {
        PrintToServer("[WarMod] Changing to the default map in %d seconds.", g_iTimeRemaining);
    }

    return Plugin_Continue;
}

void ExecuteMapReset()
{
    char defaultMap[64];
    g_cvDefaultMap.GetString(defaultMap, sizeof(defaultMap));

    if (!IsMapValid(defaultMap))
    {
        LogError("[WarMod] Auto-reset failed: map '%s' is invalid.", defaultMap);
        return;
    }

    if (g_bMatchLive && g_cvCancelMatch.BoolValue)
    {
        ServerCommand("wm_match_cancel");
    }

    PrintToServer("[WarMod] Empty-server delay elapsed. Changing to '%s'.", defaultMap);
    ForceChangeLevel(defaultMap, "WarMod Auto Reset - Server Empty");
}

void CancelResetTimer()
{
    if (g_hResetTimer != null)
    {
        delete g_hResetTimer;
        g_hResetTimer = null;
    }
    g_iTimeRemaining = 0;
}

int GetHumanClientCount()
{
    int count = 0;
    bool ignoreBots = g_cvIgnoreBots.BoolValue;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientConnected(i))
        {
            if (ignoreBots && (IsFakeClient(i) || IsClientSourceTV(i)))
            {
                continue;
            }
            count++;
        }
    }

    return count;
}
