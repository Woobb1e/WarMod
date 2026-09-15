#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>

// Definitions & Constants

#define PLUGIN_VERSION      "1.3.4"
#define WM_STATUS_LIVE_1    5
#define WM_STATUS_LIVE_2    8

enum HostnameState {
    STATE_WARMUP,
    STATE_LIVE,
    STATE_END
}

// Global Variables (Handles, Booleans, Strings)

ConVar g_cvHostnameInfo;
ConVar g_cvMaxPlayers;
ConVar g_cvHostname;
ConVar g_cvWarModStatus;
ConVar g_cvTScore;
ConVar g_cvCTScore;
ConVar g_cvBotCount;
ConVar g_cvStatus;

bool   g_bEnabled;
bool   g_bIsUpdating;
bool   g_bFirstRoundComplete;
bool   g_bMatchEnded;
bool   g_bNewMatchLive;

char   g_sBaseHostname[256];
char   g_sLastHostname[256];

HostnameState g_CurrentState;

// Plugin Information

public Plugin myinfo = {

    name        = "WarMod Manager - Hostname",
    author      = "Woobbie",
    description = "Dynamic server hostname for WarMod match states",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/Woobb1e"

};

// Standard Callbacks (Plugin Start/End, Map Start)

public void OnPluginStart() {
    LoadTranslations("warmod_manager/hostname");

    g_cvHostnameInfo = CreateConVar("wm_hostname_info", "1", "Enable/disable dynamic hostname", FCVAR_NOTIFY, true, 0.0, true, 1.0);
    g_cvHostname     = FindConVar("hostname");
    g_cvMaxPlayers   = FindConVar("wm_max_players");
    g_cvWarModStatus = FindConVar("wm_status");

    g_bEnabled = g_cvHostnameInfo.BoolValue;

    if (g_cvHostname != null) {
        g_cvHostname.GetString(g_sBaseHostname, sizeof(g_sBaseHostname));
        g_cvHostname.AddChangeHook(OnHostnameConVarChanged);
    }

    g_cvHostnameInfo.AddChangeHook(OnPluginEnableChanged);
    if (g_cvMaxPlayers != null) {
        g_cvMaxPlayers.AddChangeHook(OnMaxPlayersChanged);
    }
    g_cvTScore = FindConVar("wm_t_score");
    g_cvCTScore = FindConVar("wm_ct_score");
    g_cvBotCount = FindConVar("wm_bot_count");
    g_cvStatus = FindConVar("wm_status");
    if (g_cvStatus != null) {
        g_cvStatus.AddChangeHook(OnStatusChanged);
    }

    HookEvent("round_start", Event_RoundStart);
    HookEvent("round_end",   Event_RoundEnd);
}

public void OnMapStart() {
    g_CurrentState = STATE_WARMUP;
    g_bFirstRoundComplete = false;
    g_bMatchEnded = false;
    g_bNewMatchLive = false;
    RequestHostnameUpdate();
}

public void OnPluginEnd() {
    if (g_bEnabled && g_cvHostname != null) {
        g_cvHostname.SetString(g_sBaseHostname);
    }
}

// Warmod Forwards

public void OnClientPutInServer(int client) {
    RequestHostnameUpdate();
}

public void OnClientDisconnect(int client) {
    CreateTimer(0.1, Timer_DelayedHostnameUpdate, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_DelayedHostnameUpdate(Handle timer) {
    RequestHostnameUpdate();
    return Plugin_Stop;
}

// WarMod Specific Callbacks (Forwards)

public void OnLiveOn3() {
    if (g_CurrentState == STATE_WARMUP) {
        g_bNewMatchLive = true;
    }
    g_CurrentState = STATE_LIVE;
    g_bFirstRoundComplete = false;
    RequestHostnameUpdate();       
}

public void Warmod_OnLiveStarting() {
    if (g_CurrentState == STATE_WARMUP) {
        g_CurrentState = STATE_LIVE;
        g_bNewMatchLive = true;
        g_bFirstRoundComplete = false;
        RequestHostnameUpdate();
    }
}

public void Warmod_OnMatchCancelled() {
    g_bMatchEnded = false;
    g_CurrentState = STATE_WARMUP;
    g_bNewMatchLive = false;
    g_bFirstRoundComplete = false;
    RequestHostnameUpdate();
}


public void OnStatusChanged(ConVar convar, const char[] oldValue, const char[] newValue) {
    int status = convar.IntValue;
    if (status == 5 || status == 8 || status >= 11) {
        if (g_CurrentState == STATE_WARMUP) {
            g_bNewMatchLive = true;
        }
        g_CurrentState = STATE_LIVE;
    }
}

public void OnEndMatch() {
    g_bMatchEnded = true;
    CreateTimer(3.0, Timer_SetMatchEndState, _, TIMER_FLAG_NO_MAPCHANGE);
}

public void Warmod_OnWarmup() {
    if (g_CurrentState == STATE_END && g_bMatchEnded) {
        return;
    }
    g_CurrentState = STATE_WARMUP;
    g_bNewMatchLive = false;
    g_bFirstRoundComplete = false;
    g_bMatchEnded = false;
    RequestHostnameUpdate();
}

public void OnResetMatch() {
    if (g_bMatchEnded) {
        return;
    }
    g_CurrentState = STATE_WARMUP;
    g_bMatchEnded = false;
    g_bNewMatchLive = false;
    RequestHostnameUpdate();
}

// Timers & Event Handlers

public Action Timer_SetMatchEndState(Handle timer) {
    g_CurrentState = STATE_END;
    g_bMatchEnded = true;
    RequestHostnameUpdate();
    return Plugin_Stop;
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast) {
    if (g_CurrentState == STATE_END && !g_bMatchEnded) {
        g_CurrentState = STATE_WARMUP;
    }
    if (g_CurrentState == STATE_LIVE && g_bFirstRoundComplete) {
        RequestHostnameUpdate();
    } else if (g_CurrentState != STATE_LIVE) {
        RequestHostnameUpdate();
    }
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast) {
    if (g_CurrentState == STATE_LIVE && !g_bFirstRoundComplete) {
        g_bFirstRoundComplete = true;
        g_bNewMatchLive = false;
        RequestHostnameUpdate();
    }
}

// ConVar Change Handlers

public void OnPluginEnableChanged(ConVar convar, const char[] oldValue, const char[] newValue) {
    g_bEnabled = convar.BoolValue;
    if (!g_bEnabled && g_cvHostname != null) {
        g_cvHostname.SetString(g_sBaseHostname);
    } else {
        RequestHostnameUpdate();
    }
}

public void OnHostnameConVarChanged(ConVar convar, const char[] oldValue, const char[] newValue) {
    if (g_bIsUpdating) return;
    strcopy(g_sBaseHostname, sizeof(g_sBaseHostname), newValue);
    RequestHostnameUpdate();
}

public void OnMaxPlayersChanged(ConVar convar, const char[] oldValue, const char[] newValue) {
    RequestHostnameUpdate();
}

// Core Logic Functions

int GetRealPlayerCount() {
    int count = 0;
    if (g_cvBotCount == null) {
        g_cvBotCount = FindConVar("wm_bot_count");
    }
    bool countBots = (g_cvBotCount != null && g_cvBotCount.BoolValue);
    for (int i = 1; i <= MaxClients; i++) {
        if (IsClientInGame(i) && !IsClientSourceTV(i) && (!IsFakeClient(i) || countBots)) {
            count++;
        }
    }
    return count;
}

void RequestHostnameUpdate() {
    if (!g_bEnabled || g_cvHostname == null) return;

    if (g_CurrentState == STATE_WARMUP && g_cvStatus != null) {
        int status = g_cvStatus.IntValue;
        if (status == 5 || status == 8 || status >= 11) {
            g_CurrentState = STATE_LIVE;
            g_bNewMatchLive = true;
            g_bFirstRoundComplete = false;
        }
    }

    char suffix[128];
    char scoreFormat[32];

    switch (g_CurrentState) {
        case STATE_WARMUP: {
            int count    = GetRealPlayerCount();
            int required = (g_cvMaxPlayers != null) ? g_cvMaxPlayers.IntValue : 10;
            int needed   = required - count;
            if (needed < 0) {
                needed = 0;
            }
            if (count >= required)
                Format(suffix, sizeof(suffix), " %T", "Hostname_Full", LANG_SERVER);
            else
                Format(suffix, sizeof(suffix), " %T", "Hostname_Waiting", LANG_SERVER, needed);
        }
        case STATE_LIVE: {
            int tScore;
            int ctScore;
            if (!g_bFirstRoundComplete) {
                if (!g_bNewMatchLive) {
                    return;
                }
                tScore = 0;
                ctScore = 0;
            } else {
                tScore  = (g_cvTScore  != null) ? g_cvTScore.IntValue  : GetTeamScore(2);
                ctScore = (g_cvCTScore != null) ? g_cvCTScore.IntValue : GetTeamScore(3);
            }
            Format(scoreFormat, sizeof(scoreFormat), "%T", "Hostname_Score", LANG_SERVER, tScore, ctScore);
            Format(suffix, sizeof(suffix), " %s", scoreFormat);
        }
        case STATE_END: {
            Format(suffix, sizeof(suffix), " %T", "Hostname_End", LANG_SERVER);
        }
        default: {
            int needed = ((g_cvMaxPlayers != null) ? g_cvMaxPlayers.IntValue : 10) - GetRealPlayerCount();
            if (needed < 0) {
                needed = 0;
            }
            Format(suffix, sizeof(suffix), " %T", "Hostname_Waiting", LANG_SERVER, needed);
        }
    }

    char finalHostname[512];
    Format(finalHostname, sizeof(finalHostname), "%s%s", g_sBaseHostname, suffix);

    if (!StrEqual(finalHostname, g_sLastHostname, false)) {
        g_bIsUpdating = true;
        g_cvHostname.SetString(finalHostname);
        g_bIsUpdating = false;
        strcopy(g_sLastHostname, sizeof(g_sLastHostname), finalHostname);
    }
}
