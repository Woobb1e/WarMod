// Ported From @FrozeDark and Fixed and Upgarded By @kam.mouh


#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>
#undef REQUIRE_PLUGIN
#include <warmod>

#define PLUGIN_VERSION "1.0.1"
#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{white}"

public Plugin myinfo =
{
    name        = "WarMod Manager - Anti-AFK",
    author      = "@kam.mouh",
    description = "AFK detection and live match spectator replacement",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/kam19m"
};

native int Warmod_Ask_OfferAFKReplace(int afkClient);
native void Warmod_Ask_CancelAFK(int afkClient);

ConVar g_cvEnable;
ConVar g_cvAfkTime;
ConVar g_cvNoSlotRecover;
ConVar g_cvActive = null;
ConVar g_cvCapStatus = null;
ConVar g_cvFight = null;
ConVar g_cvFreezeTime = null;

int g_iAfkTimeChecks;
bool g_bClientAFK[MAXPLAYERS + 1];
int g_iAfkChecks[MAXPLAYERS + 1];
float g_fNextCheck[MAXPLAYERS + 1];
int g_iPrevButtons[MAXPLAYERS + 1];
int g_iSecondCounter;

bool g_bMatchLive = false;
bool g_bInFreezeTime = false;
bool g_bRoundEnded = false;
float g_fLiveOn3At = 0.0;

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    CreateNative("Warmod_AFK_IsClientAFK", Native_IsClientAFK);
    CreateNative("Warmod_AFK_ShouldBlockSlotRecover", Native_ShouldBlockSlotRecover);

    MarkNativeAsOptional("Warmod_Ask_OfferAFKReplace");
    MarkNativeAsOptional("Warmod_Ask_CancelAFK");
    MarkNativeAsOptional("Warmod_IsMatchLive");
    MarkNativeAsOptional("Warmod_IsHalfTime");

    RegPluginLibrary("warmod_manager_afk");

    if (late)
    {
        g_bMatchLive = (GetFeatureStatus(FeatureType_Native, "Warmod_IsMatchLive") == FeatureStatus_Available && Warmod_IsMatchLive());
        if (g_bMatchLive)
        {
            g_fLiveOn3At = GetGameTime();
        }
    }
    return APLRes_Success;
}

public void OnPluginStart()
{
    LoadTranslations("warmod_manager/afk");

    g_cvEnable = CreateConVar("wm_afk_enable", "1", "Enable/disable WarMod Manager Anti-AFK system (1 = enabled, 0 = disabled).", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvAfkTime = CreateConVar("wm_afk_time", "25", "How long in seconds a player must be idle to be marked AFK (0 = disabled).", FCVAR_NONE, true, 0.0);
    g_cvNoSlotRecover = CreateConVar("wm_no_slot_recover", "1", "Block AFK-kicked players from reclaiming their slot on reconnect (1 = blocked, 0 = allowed).", FCVAR_NONE, true, 0.0, true, 1.0);

    AutoExecConfig(true, "warmod_manager_afk");

    UpdateAfkThreshold();
    g_cvAfkTime.AddChangeHook(OnAfkTimeChanged);
    g_cvEnable.AddChangeHook(OnAfkEnableChanged);

    AddCommandListener(Command_AnyClientCommand, "");

    HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("round_freeze_end", Event_RoundFreezeEnd, EventHookMode_PostNoCopy);
    HookEvent("round_end", Event_RoundEnd, EventHookMode_PostNoCopy);
    HookEvent("player_team", Event_PlayerTeam);
    HookEvent("player_spawn", Event_PlayerSpawn);
    HookEvent("player_death", Event_PlayerDeath);

    CreateTimer(1.0, Timer_AfkSecondTick, _, TIMER_REPEAT);
}

public void OnAllPluginsLoaded()
{
    if (g_cvActive == null) g_cvActive = FindConVar("wm_active");
    if (g_cvCapStatus == null) g_cvCapStatus = FindConVar("wm_captain_status");
    if (g_cvFight == null) g_cvFight = FindConVar("wm_captains_fight_active");
    if (g_cvFreezeTime == null) g_cvFreezeTime = FindConVar("mp_freezetime");

    if (!g_bMatchLive && GetFeatureStatus(FeatureType_Native, "Warmod_IsMatchLive") == FeatureStatus_Available)
    {
        g_bMatchLive = Warmod_IsMatchLive();
        if (g_bMatchLive)
        {
            g_fLiveOn3At = GetGameTime();
        }
    }
}

public void OnMapStart()
{
    g_bInFreezeTime = false;
    g_bRoundEnded = false;
    g_iSecondCounter = 0;
    ResetAllClientsAFK();
}

public void OnMapEnd()
{
    g_bMatchLive = false;
    g_bInFreezeTime = false;
    g_bRoundEnded = false;
    g_iSecondCounter = 0;
    ResetAllClientsAFK();
}

public void OnClientPutInServer(int client)
{
    ResetClientAFKState(client);
}

public void OnClientDisconnect(int client)
{
    if (client > 0 && client <= MaxClients && g_bClientAFK[client])
    {
        CancelAFKReplacement(client);
    }
    ResetClientAFKState(client);
}

public void OnClientSettingsChanged(int client)
{
    if (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client))
    {
        MarkClientActive(client);
    }
}

public void OnLiveOn3()
{
    g_bMatchLive = true;
    g_fLiveOn3At = GetGameTime();
    g_bInFreezeTime = false;
    g_bRoundEnded = false;
    ResetAllClientsAFK();
}

public void Warmod_OnLiveStarting()
{
    g_bMatchLive = false;
    ResetAllClientsAFK();
}

public void OnHalfTime()
{
    g_bMatchLive = false;
    ResetAllClientsAFK();
}

public void OnEndMatch()
{
    g_bMatchLive = false;
    ResetAllClientsAFK();
}

public void OnResetHalf()
{
    g_bMatchLive = false;
    ResetAllClientsAFK();
}

public void OnResetMatch()
{
    g_bMatchLive = false;
    ResetAllClientsAFK();
}

public void Warmod_OnWarmup()
{
    g_bMatchLive = false;
    ResetAllClientsAFK();
}

public void Warmod_OnMatchCancelled()
{
    g_bMatchLive = false;
    ResetAllClientsAFK();
}

public void OnAfkTimeChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    UpdateAfkThreshold();
    if (g_iAfkTimeChecks <= 0)
    {
        ResetAllClientsAFK();
    }
}

public void OnAfkEnableChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (!g_cvEnable.BoolValue)
    {
        ResetAllClientsAFK();
    }
}

void UpdateAfkThreshold()
{
    int sec = g_cvAfkTime.IntValue;
    g_iAfkTimeChecks = (sec > 0) ? (sec * 10) : 0;
}

void ResetClientAFKState(int client)
{
    if (client > 0 && client <= MaxClients)
    {
        g_bClientAFK[client] = false;
        g_iAfkChecks[client] = 0;
        g_fNextCheck[client] = 0.0;
        g_iPrevButtons[client] = 0;
    }
}

void ResetAllClientsAFK()
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_bClientAFK[i])
        {
            CancelAFKReplacement(i);
        }
        ResetClientAFKState(i);
    }
}

bool IsCaptainPhaseBlocked()
{
    if (g_cvFight != null && g_cvFight.BoolValue)
    {
        return true;
    }
    if (g_cvCapStatus != null)
    {
        int status = g_cvCapStatus.IntValue;
        if (status >= 1 && status <= 8 && status != 6)
        {
            return true;
        }
    }
    return false;
}

bool IsMatchLiveNow()
{
    if (!g_bMatchLive)
    {
        return false;
    }

    if (GetFeatureStatus(FeatureType_Native, "Warmod_IsHalfTime") == FeatureStatus_Available && Warmod_IsHalfTime())
    {
        g_bMatchLive = false;
        ResetAllClientsAFK();
        return false;
    }

    if (GetFeatureStatus(FeatureType_Native, "Warmod_IsMatchLive") == FeatureStatus_Available)
    {
        if (Warmod_IsMatchLive())
        {
            return true;
        }

        if ((GetGameTime() - g_fLiveOn3At) > 3.0)
        {
            g_bMatchLive = false;
            ResetAllClientsAFK();
            return false;
        }
    }

    return true;
}

bool ShouldPauseAfkCount()
{
    if (!g_cvEnable.BoolValue || g_iAfkTimeChecks <= 0)
    {
        return true;
    }
    if (g_cvActive != null && !g_cvActive.BoolValue)
    {
        return true;
    }
    if (IsCaptainPhaseBlocked())
    {
        return true;
    }
    if (g_bInFreezeTime || g_bRoundEnded)
    {
        return true;
    }
    return false;
}

public Action Command_AnyClientCommand(int client, const char[] command, int argc)
{
    if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
    {
        return Plugin_Continue;
    }

    if (StrEqual(command, "spec_mode", false)
        || StrEqual(command, "spec_player", false)
        || StrEqual(command, "VModEnable", false)
        || StrEqual(command, "vban", false)
        || StrEqual(command, "joingame", false))
    {
        return Plugin_Continue;
    }

    MarkClientActive(client);
    return Plugin_Continue;
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    if (g_cvFreezeTime == null) g_cvFreezeTime = FindConVar("mp_freezetime");
    g_bInFreezeTime = (g_cvFreezeTime != null && g_cvFreezeTime.FloatValue > 0.0);
    g_bRoundEnded = false;
}

public void Event_RoundFreezeEnd(Event event, const char[] name, bool dontBroadcast)
{
    g_bInFreezeTime = false;
    g_bRoundEnded = false;
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    g_bInFreezeTime = false;
    g_bRoundEnded = true;
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (client > 0 && client <= MaxClients)
    {
        g_fNextCheck[client] = GetGameTime() + 0.1;
    }
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (client <= 0 || client > MaxClients)
    {
        return;
    }

    if (g_bClientAFK[client])
    {
        g_bClientAFK[client] = false;
        CancelAFKReplacement(client);
        int halfChecks = (g_iAfkTimeChecks / 2) + 1;
        g_iAfkChecks[client] = (g_iAfkTimeChecks > 0) ? halfChecks : 0;
    }
}

public void Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
    {
        return;
    }

    int oldTeam = event.GetInt("oldteam");
    int newTeam = event.GetInt("team");
    if (oldTeam == newTeam)
    {
        return;
    }

    if (g_bClientAFK[client])
    {
        CancelAFKReplacement(client);
    }
    ResetClientAFKState(client);

    if (IsMatchLiveNow() && newTeam <= CS_TEAM_SPECTATOR)
    {
        CreateTimer(0.3, Timer_OfferAFKToNewSpectator, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
    }
}

public Action Timer_OfferAFKToNewSpectator(Handle timer, any userid)
{
    if (!g_cvEnable.BoolValue || !IsMatchLiveNow())
    {
        return Plugin_Stop;
    }

    int spec = GetClientOfUserId(userid);
    if (spec <= 0 || !IsClientInGame(spec) || IsFakeClient(spec) || GetClientTeam(spec) > CS_TEAM_SPECTATOR)
    {
        return Plugin_Stop;
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != spec && g_bClientAFK[i] && IsClientInGame(i) && !IsFakeClient(i))
        {
            int team = GetClientTeam(i);
            if (team == CS_TEAM_T || team == CS_TEAM_CT)
            {
                OfferAFKReplacement(i);
                break;
            }
        }
    }
    return Plugin_Stop;
}

public Action OnPlayerRunCmd(int client, int &buttons, int &impulse, float vel[3], float angles[3], int &weapon, int &subtype, int &cmdnum, int &tickcount, int &seed, int mouse[2])
{
    if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client) || IsClientSourceTV(client))
    {
        return Plugin_Continue;
    }

    if (ShouldPauseAfkCount())
    {
        g_iPrevButtons[client] = buttons;
        if (IsCaptainPhaseBlocked() || !g_cvEnable.BoolValue || g_iAfkTimeChecks <= 0)
        {
            if (g_bClientAFK[client])
            {
                CancelAFKReplacement(client);
            }
            ResetClientAFKState(client);
        }
        return Plugin_Continue;
    }

    int team = GetClientTeam(client);
    if (team != CS_TEAM_T && team != CS_TEAM_CT)
    {
        if (g_bClientAFK[client])
        {
            CancelAFKReplacement(client);
        }
        ResetClientAFKState(client);
        return Plugin_Continue;
    }

    bool moved = (mouse[0] != 0 || mouse[1] != 0 || weapon != 0 || buttons != g_iPrevButtons[client]);
    g_iPrevButtons[client] = buttons;

    if (moved)
    {
        MarkClientActive(client);
        return Plugin_Continue;
    }

    float gameTime = GetGameTime();
    if (gameTime < g_fNextCheck[client])
    {
        return Plugin_Continue;
    }
    g_fNextCheck[client] = gameTime + 0.1;

    if (!IsPlayerAlive(client))
    {
        int halfChecks = (g_iAfkTimeChecks / 2) + 1;
        if (g_iAfkChecks[client] < halfChecks)
        {
            g_iAfkChecks[client] = halfChecks;
        }
        return Plugin_Continue;
    }

    if (g_bClientAFK[client])
    {
        return Plugin_Continue;
    }

    g_iAfkChecks[client]++;
    if (g_iAfkChecks[client] >= g_iAfkTimeChecks)
    {
        g_iAfkChecks[client] = 0;
        g_bClientAFK[client] = true;
        OnClientAfk(client);
    }

    return Plugin_Continue;
}

void MarkClientActive(int client)
{
    g_iAfkChecks[client] = 0;
    if (g_bClientAFK[client])
    {
        g_bClientAFK[client] = false;
        OnClientUnAfk(client);
    }
}

void OnClientAfk(int client)
{
    if (IsMatchLiveNow())
    {
        PrintAFKStatusChat(client, "ChatMessage_IsAFK", "{white}Player {lightgreen}%N{white} is idle ({red}AFK{white})");
        DropPlayerBomb(client);
        OfferAFKReplacement(client);
    }
    else
    {
        PrintAFKStatusChatAll(client, "ChatMessage_IsAFK", "{white}Player {lightgreen}%N{white} is idle ({red}AFK{white})");
    }
}

void OnClientUnAfk(int client)
{
    CancelAFKReplacement(client);

    if (IsMatchLiveNow())
    {
        PrintAFKStatusChat(client, "ChatMessage_AFKContinue", "{white}Player {lightgreen}%N{white} has {lightgreen}continued playing{white}!");
    }
    else
    {
        PrintAFKStatusChatAll(client, "ChatMessage_AFKContinue", "{white}Player {lightgreen}%N{white} has {lightgreen}continued playing{white}!");
    }
}

void PrintAFKStatusChat(int afkClient, const char[] phrase, const char[] fallbackFmt)
{
    int team = GetClientTeam(afkClient);
    int oppositeTeam = (team == CS_TEAM_T) ? CS_TEAM_CT : CS_TEAM_T;
    bool hasPhrase = TranslationPhraseExists(phrase);

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != afkClient && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) != oppositeTeam)
        {
            if (hasPhrase)
            {
                SetGlobalTransTarget(i);
                CPrintToChat(i, "%s %t", PREFIX, phrase, afkClient);
            }
            else
            {
                char msg[256];
                Format(msg, sizeof(msg), fallbackFmt, afkClient);
                CPrintToChat(i, "%s %s", PREFIX, msg);
            }
        }
    }
}

void PrintAFKStatusChatAll(int afkClient, const char[] phrase, const char[] fallbackFmt)
{
    bool hasPhrase = TranslationPhraseExists(phrase);

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            if (hasPhrase)
            {
                SetGlobalTransTarget(i);
                CPrintToChat(i, "%s %t", PREFIX, phrase, afkClient);
            }
            else
            {
                char msg[256];
                Format(msg, sizeof(msg), fallbackFmt, afkClient);
                CPrintToChat(i, "%s %s", PREFIX, msg);
            }
        }
    }
}

void DropPlayerBomb(int client)
{
    if (!IsPlayerAlive(client))
    {
        return;
    }

    int bomb = GetPlayerWeaponSlot(client, CS_SLOT_C4);
    if (bomb != -1 && IsValidEntity(bomb))
    {
        CS_DropWeapon(client, bomb, true, true);
    }
}

void OfferAFKReplacement(int client)
{
    if (!IsMatchLiveNow())
    {
        return;
    }

    if (GetFeatureStatus(FeatureType_Native, "Warmod_Ask_OfferAFKReplace") == FeatureStatus_Available)
    {
        Warmod_Ask_OfferAFKReplace(client);
    }
}

void CancelAFKReplacement(int client)
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_Ask_CancelAFK") == FeatureStatus_Available)
    {
        Warmod_Ask_CancelAFK(client);
    }
}

public Action Timer_AfkSecondTick(Handle timer)
{
    if (!g_cvEnable.BoolValue || !IsMatchLiveNow() || g_bInFreezeTime || g_bRoundEnded || IsCaptainPhaseBlocked())
    {
        return Plugin_Continue;
    }

    if (g_cvActive != null && !g_cvActive.BoolValue)
    {
        return Plugin_Continue;
    }

    g_iSecondCounter++;
    if (g_iSecondCounter < 5)
    {
        return Plugin_Continue;
    }
    g_iSecondCounter = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!g_bClientAFK[i])
        {
            continue;
        }

        if (!IsClientInGame(i) || IsFakeClient(i))
        {
            ResetClientAFKState(i);
            continue;
        }

        int team = GetClientTeam(i);
        if (team != CS_TEAM_T && team != CS_TEAM_CT)
        {
            ResetClientAFKState(i);
            continue;
        }

        if (!IsPlayerAlive(i))
        {
            g_bClientAFK[i] = false;
            CancelAFKReplacement(i);
            int halfChecks = (g_iAfkTimeChecks / 2) + 1;
            g_iAfkChecks[i] = (g_iAfkTimeChecks > 0) ? halfChecks : 0;
            continue;
        }

        if (!IsClientTimingOut(i))
        {
            DropPlayerBomb(i);
            OfferAFKReplacement(i);
        }
    }

    return Plugin_Continue;
}

public int Native_IsClientAFK(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    if (client <= 0 || client > MaxClients || !IsClientInGame(client))
    {
        return false;
    }
    return g_bClientAFK[client];
}

public int Native_ShouldBlockSlotRecover(Handle plugin, int numParams)
{
    return g_cvNoSlotRecover.BoolValue;
}
