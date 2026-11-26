#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>
#undef REQUIRE_PLUGIN
#include <warmod>

#pragma newdecls required

#define PLUGIN_VERSION "2.8.9"
#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{white}"

#define CAPTAIN_CLASS_WAIT_TICKS 20
#define CAPTAIN_SPAWN_RETRY_CYCLES 3
#define CAPTAIN_READY_REPROMPT_SECONDS 10
#define CAPTAIN_READY_PANEL_DELAY 1.5
#define CAPTAIN_JOINSTATE_PICKING_CLASS 2

enum
{
    CAPTAIN_STATUS_IDLE = 0,
    CAPTAIN_STATUS_SELECTING,
    CAPTAIN_STATUS_FIGHT_RESTART,
    CAPTAIN_STATUS_FIGHT_LIVE,
    CAPTAIN_STATUS_DRAFTING,
    CAPTAIN_STATUS_READY_CHECK,
    CAPTAIN_STATUS_KNIFE_ROUND,
    CAPTAIN_STATUS_KNIFE_VOTE,
    CAPTAIN_STATUS_HALFTIME_READY
};

ConVar g_cvCaptainsMod;
ConVar g_cvCaptainsAutoSelectTime;
ConVar g_cvMinReady;
ConVar g_cvMaxPlayers;
ConVar g_cvActive;
ConVar g_cvCaptainsFightActive;
ConVar g_cvHalfReady;
ConVar g_cvCaptainStatus;
ConVar g_cvTeamT;
ConVar g_cvTeamCT;
GlobalForward g_fwdOnCaptainStatusChange;

int g_iCaptainT = 0;
int g_iCaptainCT = 0;
int g_iWinner = 0;
int g_iLoser = 0;
int g_iReadyCountdown = 30;

int g_iLastChoose = 0;
int g_iPickUserId[9];
int g_iPickCount = 0;

bool g_bCaptainsModeActive = false;
bool g_bCaptainsChosen = false;
bool g_bCaptainsPlayed = false;
bool g_bMatchFinished = false;
bool g_bKnifeRoundInProgress = false; 
bool g_b1v1FightLive = false;
bool g_bFightRestartPending = false;
bool g_bReadyPhaseActive = false;
int g_iAutoSelectCountdown = -1;
int g_iFightRound = 0;

bool g_bPlayerReady[MAXPLAYERS + 1];
bool g_bSpectatorAttached[MAXPLAYERS + 1];
int g_iReadyRepromptTicks[MAXPLAYERS + 1];
bool g_bReadyPromptShown[MAXPLAYERS + 1];
int g_iCaptainLateJoinWatchAttempts[MAXPLAYERS + 1];
bool g_bCaptainDraftLateJoin[MAXPLAYERS + 1];
bool g_bCaptainDraftAbandonPending = false;
int g_iCaptainFightCameraTargetUserId = 0;
bool g_bHalfReadyActive = false;
Handle g_hReadyTimer = null;
Handle g_hHalfStart = null;
Handle g_hActivationTimer = null;
Handle g_hKnifeVoteTimer = null;

Handle g_hFight1 = null;
Handle g_hFight2 = null;
Handle g_hFight3 = null;
Handle g_hFight4 = null;
Handle g_hFightTakeover = null;

float g_fSetPosCT[3];
float g_fSetAngCT[3];
bool g_bSetCT = false;

float g_fSetPosT[3];
float g_fSetAngT[3];
bool g_bSetT = false;

Handle g_hFightWait = null;
int g_iFightWaitTicks = 0;

public Plugin myinfo = {
    name        = "WarMod Manager - Captains",
    author      = "@kam.mouh x Woobbie",
    description = "Provides captain system with instant arena teleport and freezetime for WarMod",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/kam19m"
};

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    CreateNative("Warmod_GetCaptainStatus", Native_GetCaptainStatus);
    CreateNative("Warmod_IsCaptain", Native_IsCaptain);
    RegPluginLibrary("warmod_manager_captain");
    return APLRes_Success;
}

public int Native_IsCaptain(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    return client > 0 && (client == g_iCaptainT || client == g_iCaptainCT);
}

int GetCaptainStatus()
{
    return (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;
}

public int Native_GetCaptainStatus(Handle plugin, int numParams)
{
    return GetCaptainStatus();
}

void SetCaptainStatus(int newStatus)
{
    if (g_cvCaptainStatus == null) return;

    int oldStatus = g_cvCaptainStatus.IntValue;
    if (oldStatus == newStatus) return;

    g_cvCaptainStatus.IntValue = newStatus;

    if (g_fwdOnCaptainStatusChange != null)
    {
        Call_StartForward(g_fwdOnCaptainStatusChange);
        Call_PushCell(newStatus);
        Call_PushCell(oldStatus);
        Call_Finish();
    }
}

public void Frame_CaptainFightSpectatorCamera(any userid)
{
    int target = GetClientOfUserId(userid);
    int captainStatus = (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;
    if (target <= 0 || !IsClientInGame(target) || !IsPlayerAlive(target)
        || !g_bCaptainsModeActive || g_iWinner != 0 || g_iLoser != 0
        || captainStatus < CAPTAIN_STATUS_SELECTING || captainStatus > CAPTAIN_STATUS_FIGHT_LIVE
        || (target != g_iCaptainT && target != g_iCaptainCT))
    {
        return;
    }

    for (int client = 1; client <= MaxClients; client++)
    {
        if (!IsClientInGame(client) || GetClientTeam(client) != CS_TEAM_SPECTATOR)
        {
            continue;
        }

        Captains_AttachSpectatorOnce(client, target);
    }
}

void Captains_AttachSpectatorOnce(int specClient, int target)
{
    if (specClient <= 0 || !IsClientInGame(specClient)
        || GetClientTeam(specClient) != CS_TEAM_SPECTATOR
        || target <= 0 || !IsClientInGame(target) || !IsPlayerAlive(target))
    {
        return;
    }

    // Only attach once so the player is free to change views later without server interference
    if (g_bSpectatorAttached[specClient])
    {
        return;
    }

    g_bSpectatorAttached[specClient] = true;

    // Physically teleport entity to target location to update PVS/leafs
    float origin[3], angles[3];
    GetClientAbsOrigin(target, origin);
    GetClientEyeAngles(target, angles);
    TeleportEntity(specClient, origin, angles, NULL_VECTOR);

    // Enforce First-Person In-Eye mode: OBS_MODE_IN_EYE = 4
    if (HasEntProp(specClient, Prop_Send, "m_iObserverMode"))
    {
        SetEntProp(specClient, Prop_Send, "m_iObserverMode", 4);
    }
    if (HasEntProp(specClient, Prop_Send, "m_hObserverTarget"))
    {
        SetEntPropEnt(specClient, Prop_Send, "m_hObserverTarget", target);
    }

    FakeClientCommand(specClient, "spec_mode 1");
    FakeClientCommand(specClient, "spec_player %d", target);
}

public void Frame_QueueCaptainSpectatorCamera(any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client)
        && GetClientTeam(client) == CS_TEAM_SPECTATOR)
    {
        Captains_QueueFightSpectatorCamera();
    }
}

void Captains_QueueFightSpectatorCamera()
{
    int captainStatus = (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;
    if (!g_bCaptainsModeActive || g_iWinner != 0 || g_iLoser != 0
        || captainStatus < CAPTAIN_STATUS_SELECTING || captainStatus > CAPTAIN_STATUS_FIGHT_LIVE)
    {
        return;
    }

    int target = GetClientOfUserId(g_iCaptainFightCameraTargetUserId);
    if (target <= 0 || !IsClientInGame(target)
        || (target != g_iCaptainT && target != g_iCaptainCT))
    {
        target = Captains_GetAliveCaptainTarget();
        if (target > 0)
        {
            g_iCaptainFightCameraTargetUserId = GetClientUserId(target);
        }
    }

    if (target <= 0 || !IsClientInGame(target) || !IsPlayerAlive(target))
    {
        return;
    }

    Frame_CaptainFightSpectatorCamera(GetClientUserId(target));
}

public void OnPluginStart()
{
    LoadTranslations("warmod_manager/captains");

    g_cvCaptainsMod = CreateConVar("wm_captains_enable", "1", "Integrate captains mode to easy start the mix", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvCaptainsAutoSelectTime = CreateConVar("wm_captains_auto_select_time", "30", "How long to wait for captains before auto select them", FCVAR_NONE, true, 0.0, true, 60.0);
    g_cvCaptainsFightActive = CreateConVar("wm_captains_fight_active", "0", "Internal: 1 while the captains fight/draft owns team joining", FCVAR_DONTRECORD);
    g_cvCaptainStatus = CreateConVar("wm_captain_status", "0", "Current Captains Manager phase code (0-8)", FCVAR_NOTIFY);
    g_fwdOnCaptainStatusChange = new GlobalForward("Warmod_Captains_OnStatusChange", ET_Ignore, Param_Cell, Param_Cell);
    g_cvHalfReady = CreateConVar("wm_captain_half_ready", "1", "Show the captains ready panel during halftime/overtime breaks (1 = on, 0 = off)", FCVAR_NONE, true, 0.0, true, 1.0);
    
    AddCommandListener(Command_JoinTeam, "jointeam");
    AddCommandListener(Command_SpectateGuard, "spectate");
    AddCommandListener(Command_CaptainSuicide, "kill");
    AddCommandListener(Command_CaptainSuicide, "explode");
    AddCommandListener(Command_CaptainBuy, "buy");
    AddCommandListener(Command_Say, "say");
    AddCommandListener(Command_Say, "say_team");
    AddCommandListener(Command_AdminCancelMatch, "cancelmatch");
    AddCommandListener(Command_AdminCancelMatch, "cm");
    RegConsoleCmd("sm_c", Command_TeamName, "Change team name (Captains only)");
    RegConsoleCmd("sm_clan", Command_TeamName, "Change team name (Captains only)");
    RegAdminCmd("sm_cpos", Command_CPos, ADMFLAG_ROOT, "Set captain fight positions");

    HookEvent("player_spawn", Event_PlayerSpawn);
    HookEvent("player_death", Event_PlayerDeath);
    HookEvent("player_team", Event_PlayerTeam, EventHookMode_Pre);
    HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("round_end", Event_RoundEnd);

    ServerCommand("mp_fadetoblack 0");

    for (int client = 1; client <= MaxClients; client++)
    {
        if (IsClientInGame(client))
        {
            SDKHook(client, SDKHook_WeaponCanUse, Hook_CaptainWeaponCanUse);
        }
    }
    
    AddCommandListener(Command_JoinClass, "joinclass");
    
    CreateTimer(1.0, Timer_EverySecond, _, TIMER_REPEAT);
}

public void OnAllPluginsLoaded()
{
    g_cvActive = FindConVar("wm_active");
    g_cvMinReady = FindConVar("wm_min_ready");
    g_cvMaxPlayers = FindConVar("wm_max_players");
    g_cvTeamT = FindConVar("wm_t");
    g_cvTeamCT = FindConVar("wm_ct");
    
    if (g_cvActive != null) g_cvActive.AddChangeHook(OnConVarChanged);
    if (g_cvMinReady != null) g_cvMinReady.AddChangeHook(OnConVarChanged);
    g_cvCaptainsMod.AddChangeHook(OnConVarChanged);
}

public void OnConVarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (convar == g_cvCaptainsMod && !g_cvCaptainsMod.BoolValue)
    {
        Captains_ResetState();
        g_bCaptainsPlayed = false;
    }

    if (convar == g_cvMinReady)
    {
        g_bMatchFinished = false;
        g_bCaptainsPlayed = false;
    }
}

public void OnMapStart()
{
    g_hReadyTimer = null;
    g_hActivationTimer = null;
    g_hKnifeVoteTimer = null;
    g_hHalfStart = null;
    g_hFight1 = null;
    g_hFight2 = null;
    g_hFight3 = null;
    g_hFight4 = null;
    g_hFightTakeover = null;
    g_hFightWait = null;
    g_bCaptainDraftAbandonPending = false;

    g_bCaptainsPlayed = false;
    g_bMatchFinished = false;
    Captains_ResetState();

    PrintToServer("[WarMod Manager] captains plugin build %s loaded", PLUGIN_VERSION);
}

public void OnMapEnd()
{
    g_bCaptainsPlayed = false;
    g_bMatchFinished = false;
    Captains_ResetState();
}

void Captains_ResetState()
{
    g_iCaptainT = 0;
    g_iCaptainCT = 0;
    g_iWinner = 0;
    g_iLoser = 0;
    g_iPickCount = 0;
    g_iAutoSelectCountdown = -1;
    g_iLastChoose = 0;
    g_iFightRound = 0;
    g_bReadyPhaseActive = false;
    g_bCaptainsChosen = false;
    g_bCaptainsModeActive = false;
    g_bKnifeRoundInProgress = false;
    g_b1v1FightLive = false;
    g_bFightRestartPending = false;
    g_bHalfReadyActive = false;
    g_iCaptainFightCameraTargetUserId = 0;
    if (g_cvCaptainsFightActive != null) g_cvCaptainsFightActive.BoolValue = false;
    SetCaptainStatus(CAPTAIN_STATUS_IDLE);
    for (int i = 1; i <= MaxClients; i++)
    {
        g_bSpectatorAttached[i] = false;
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            CancelClientMenu(i);
        }
    }
    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }

    if (g_hActivationTimer != null)
    {
        delete g_hActivationTimer;
        g_hActivationTimer = null;
    }

    KillFightChain();
    if (g_hHalfStart != null) { delete g_hHalfStart; g_hHalfStart = null; }
    if (g_hKnifeVoteTimer != null) { delete g_hKnifeVoteTimer; g_hKnifeVoteTimer = null; }
}

/* Captains_HandleCaptainAbandon */

bool Captains_HandleCaptainAbandon(int client)
{
    if (client <= 0 || !g_bCaptainsModeActive) return false;
    if (g_iWinner != 0 || g_iLoser != 0) return false;      /* draft phase handled elsewhere */
    if (client != g_iCaptainT && client != g_iCaptainCT) return false;

    int seatTeam = (client == g_iCaptainT) ? 2 : 3;
    KillFightChain();
    if (g_hFightTakeover != null) { delete g_hFightTakeover; g_hFightTakeover = null; }
    g_b1v1FightLive = false;
    g_bKnifeRoundInProgress = false;
    if (g_iCaptainT == client)  g_iCaptainT = 0;
    if (g_iCaptainCT == client) g_iCaptainCT = 0;

    g_bCaptainsChosen = false;
    g_bFightRestartPending = true;

    CPrintToChatAll("%s %t", PREFIX, "Captain Left Fight");

    int replacement = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == client) continue;
        if (!IsClientInGame(i) || IsFakeClient(i)) continue;
        if (GetClientTeam(i) == 1) { replacement = i; break; }
    }

    if (replacement != 0)
    {
        CS_SwitchTeam(replacement, seatTeam);
    }
    else
    {
        g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
        SetCaptainStatus(CAPTAIN_STATUS_SELECTING);
        ServerCommand("mp_restartgame 1");
    }

    return true;
}

public void OnClientPutInServer(int client)
{
    SDKHook(client, SDKHook_WeaponCanUse, Hook_CaptainWeaponCanUse);
    g_bPlayerReady[client] = false;
    g_bSpectatorAttached[client] = false;
    g_bReadyPromptShown[client] = false;
    g_iReadyRepromptTicks[client] = 0;
    g_iCaptainLateJoinWatchAttempts[client] = 0;
    g_bCaptainDraftLateJoin[client] = false;
    CheckCaptainActivation();
}

public Action Hook_CaptainWeaponCanUse(int client, int weapon)
{
    if (g_bCaptainsModeActive && g_iWinner == 0 && g_iLoser == 0 &&
        (client == g_iCaptainT || client == g_iCaptainCT))
    {
        char classname[64];
        if (!IsValidEntity(weapon) || !GetEntityClassname(weapon, classname, sizeof(classname)) ||
            (!StrEqual(classname, "weapon_knife") && !StrEqual(classname, "weapon_c4")))
        {
            return Plugin_Handled;
        }
    }

    return Plugin_Continue;
}

public Action Command_CaptainBuy(int client, const char[] command, int args)
{
    if (g_bCaptainsModeActive && g_iWinner == 0 && g_iLoser == 0)
    {
        return Plugin_Handled;
    }

    return Plugin_Continue;
}

public Action Command_CaptainSuicide(int client, const char[] command, int args)
{
    if (client > 0 && IsClientInGame(client) && g_bCaptainsModeActive &&
        !g_b1v1FightLive && g_iWinner == 0 && g_iLoser == 0 &&
        (client == g_iCaptainT || client == g_iCaptainCT))
    {
        char translation[32];
        strcopy(translation, sizeof(translation),
            client == g_iCaptainT ? "Captain T Switch Spec" : "Captain CT Switch Spec");
        CPrintToChat(client, "%s %T", PREFIX, translation, client);
        return Plugin_Handled;
    }

    return Plugin_Continue;
}

void CheckCaptainActivation()
{
    if (!g_cvCaptainsMod.BoolValue) return;
    if (g_bCaptainDraftAbandonPending) return;
    if (g_bCaptainsPlayed || g_bCaptainsModeActive || g_bMatchFinished) return;
    if (g_cvActive != null && !g_cvActive.BoolValue) return;
    if (GetFeatureStatus(FeatureType_Native, "Warmod_IsMatchLive") == FeatureStatus_Available && Warmod_IsMatchLive())
    {
        g_bCaptainsPlayed = true;
        return;
    }
        
    if (!g_bCaptainsModeActive && !g_bCaptainsChosen)
    {
        int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
        if (GetRealClientCount() >= minReady)
        {
            CPrintToChatAll("%s %t", PREFIX, "One per team");
            g_bCaptainsModeActive = true;
            g_iCaptainFightCameraTargetUserId = 0;
            if (g_cvCaptainsFightActive != null) g_cvCaptainsFightActive.BoolValue = true;
            SetCaptainStatus(CAPTAIN_STATUS_SELECTING);
            Captains_SetCoreReadySystem(false);
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
            
            for (int i = 1; i <= MaxClients; i++)
            {
                if (IsClientInGame(i) && GetClientTeam(i) > 1)
                {
                    ChangeClientTeam(i, 1);
                }
            }
        }
    }
}

public void OnClientDisconnect(int client)
{
    g_bPlayerReady[client] = false;
    g_bSpectatorAttached[client] = false;
    g_bReadyPromptShown[client] = false;
    g_iCaptainLateJoinWatchAttempts[client] = 0;
    g_bCaptainDraftLateJoin[client] = false;
    
    if (Captains_HandleCaptainAbandon(client))
    {
        return;
    }
    
    if (Captains_IsDraftCaptain(client))
    {
        Captains_CancelDraftForCaptainDeparture(client);
        return;
    }
    
    if (g_iCaptainT == client)
    {
        g_iCaptainT = 0;
        if (g_bCaptainsModeActive)
        {
            g_bCaptainsChosen = false;
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
        }
        else if (g_bCaptainsChosen)
        {
            for (int i = 1; i <= MaxClients; i++)
            {
                if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) == 2 && i != client)
                {
                    g_iCaptainT = i;
                    break;
                }
            }
        }
    }
    else if (g_iCaptainCT == client)
    {
        g_iCaptainCT = 0;
        if (g_bCaptainsModeActive)
        {
            g_bCaptainsChosen = false;
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
        }
        else if (g_bCaptainsChosen)
        {
            for (int i = 1; i <= MaxClients; i++)
            {
                if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) == 3 && i != client)
                {
                    g_iCaptainCT = i;
                    break;
                }
            }
        }
    }
}

public Action Timer_EverySecond(Handle timer)
{
    if (g_iAutoSelectCountdown > 0)
    {
        g_iAutoSelectCountdown--;
        if (g_iAutoSelectCountdown == 0)
        {
            bool bSuccessT = true;
            bool bSuccessCT = true;
            
            if (g_iCaptainT == 0)
            {
                int target = Captains_GetRandomSpectator();
                if (target > 0)
                {
                    g_iCaptainT = target;
                    if (GetClientTeam(target) != 2) CS_SwitchTeam(target, 2);
                }
                else bSuccessT = false;
            }
            if (g_iCaptainCT == 0)
            {
                int target = Captains_GetRandomSpectator();
                if (target > 0 && target != g_iCaptainT)
                {
                    g_iCaptainCT = target;
                    if (GetClientTeam(target) != 3) CS_SwitchTeam(target, 3);
                }
                else bSuccessCT = false;
            }
            
            if (!bSuccessT || !bSuccessCT || g_iCaptainT == g_iCaptainCT)
            {
                g_iAutoSelectCountdown = 5;
            }
            else
            {
                Captains_BeginFightSetup();
            }
        }
        else
        {
            PrintCenterTextAll("%t", "Autoselecting", g_iAutoSelectCountdown);
        }
    }

    if (!g_bCaptainsModeActive && !g_bCaptainsChosen && !g_bCaptainsPlayed && !g_bMatchFinished)
    {
        CheckCaptainActivation();
    }

    return Plugin_Continue;
}

public Action Timer_DelayStart1v1(Handle timer)
{
    g_hFightWait = null;

    if (g_iCaptainT == 0 || g_iCaptainCT == 0 || g_iCaptainT == g_iCaptainCT)
        return Plugin_Stop;

    if (!Captains_ValidateFighterSeat(g_iCaptainT) || !Captains_ValidateFighterSeat(g_iCaptainCT))
    {
        g_iFightWaitTicks = 0;
        if (g_iAutoSelectCountdown == -1)
        {
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
        }
        SetCaptainStatus(CAPTAIN_STATUS_SELECTING);
        return Plugin_Stop;
    }

    Captains_EnsureFighterSpawn(g_iCaptainT);
    Captains_EnsureFighterSpawn(g_iCaptainCT);

    if (!IsPlayerAlive(g_iCaptainT) || !IsPlayerAlive(g_iCaptainCT))
    {
        g_iFightWaitTicks++;

        if (g_iFightWaitTicks == 1)
        {
            CPrintToChatAll("%s %t", PREFIX, "Waiting Fight Spawn");
        }

        if (g_iFightWaitTicks < CAPTAIN_CLASS_WAIT_TICKS * CAPTAIN_SPAWN_RETRY_CYCLES)
        {
            g_hFightWait = CreateTimer(0.5, Timer_DelayStart1v1, _, TIMER_FLAG_NO_MAPCHANGE);
        }
        else
        {
            g_iFightWaitTicks = 0;
            Captains_ReleaseUnpickedCaptain(g_iCaptainT);
            Captains_ReleaseUnpickedCaptain(g_iCaptainCT);
        }

        return Plugin_Stop;
    }

    g_iFightWaitTicks = 0;
    Captains_Start1v1Fight();
    return Plugin_Stop;
}

/* Captains_ValidateFighterSeat */

bool Captains_ValidateFighterSeat(int client)
{
    return (client > 0 && IsClientInGame(client) && GetClientTeam(client) > 1);
}

/* Captains_EnsureFighterSpawn */

void Captains_EnsureFighterSpawn(int client)
{
    if (!Captains_ValidateFighterSeat(client) || IsPlayerAlive(client))
    {
        return;
    }

    if (HasEntProp(client, Prop_Send, "m_iClass") && GetEntProp(client, Prop_Send, "m_iClass") == 0)
    {
        Captains_OpenClassMenuIfDead(client);
        return;
    }

    CS_RespawnPlayer(client);
}

int Captains_GetRandomSpectator()
{
    int[] clients = new int[MaxClients];
    int total = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1 && i != g_iCaptainT && i != g_iCaptainCT)
            clients[total++] = i;
    }
    
    if (total > 0) return clients[GetRandomInt(0, total - 1)];
    return 0;
}

void PrintCaptainTeamLocked(int client)
{
    if (client <= 0 || !IsClientInGame(client)) return;
    if (TranslationPhraseExists("Captain Team Locked"))
    {
        CPrintToChat(client, "%s %T", PREFIX, "Captain Team Locked", client);
    }
    else if (TranslationPhraseExists("Cannot change team"))
    {
        CPrintToChat(client, "%s %T", PREFIX, "Cannot change team", client);
    }
    else
    {
        CPrintToChat(client, "%s {white}Team change is locked during the Captains phase!", PREFIX);
    }
}

public Action Command_JoinTeam(int client, const char[] command, int args)
{
    if (!g_cvCaptainsMod.BoolValue || client <= 0 || client > MaxClients
        || !IsClientInGame(client))
        return Plugin_Continue;

    int captainFightStatus = (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;

    if (captainFightStatus == CAPTAIN_STATUS_IDLE && !g_bCaptainsModeActive)
    {
        return Plugin_Continue;
    }

    bool isCaptain = (client == g_iCaptainT || client == g_iCaptainCT);

    char autoTeamArg[16];
    if (args > 0)
    {
        GetCmdArg(1, autoTeamArg, sizeof(autoTeamArg));
    }
    bool autoAssign = args == 0 || StrEqual(autoTeamArg, "auto", false)
        || StrEqual(autoTeamArg, "0", false) || StrEqual(autoTeamArg, "5", false);

    /* --------------------------------------------------
     * Auto-Assign during all captain phases
     * -------------------------------------------------- */

    if (autoAssign && captainFightStatus >= CAPTAIN_STATUS_SELECTING
        && captainFightStatus <= CAPTAIN_STATUS_KNIFE_VOTE)
    {
        // 1. Captain selection phase
        if (captainFightStatus == CAPTAIN_STATUS_SELECTING)
        {
            bool hasT = g_iCaptainT > 0 && IsClientInGame(g_iCaptainT);
            bool hasCT = g_iCaptainCT > 0 && IsClientInGame(g_iCaptainCT);
            int openCaptainTeam = !hasT ? CS_TEAM_T : (!hasCT ? CS_TEAM_CT : 0);

            // Open seat available: make this player the missing captain
            if (openCaptainTeam != 0 && client != g_iCaptainT && client != g_iCaptainCT)
            {
                if (openCaptainTeam == CS_TEAM_T)
                {
                    g_iCaptainT = client;
                }
                else
                {
                    g_iCaptainCT = client;
                }

                // The seat is assigned first so Event_PlayerTeam sees it already filled
                if (GetClientTeam(client) != openCaptainTeam)
                {
                    CS_SwitchTeam(client, openCaptainTeam);
                }
                Captains_OpenClassMenuIfDead(client);

                // Both seats are now occupied: start the 1v1 fight takeover chain
                if (g_iCaptainT > 0 && IsClientInGame(g_iCaptainT)
                    && g_iCaptainCT > 0 && IsClientInGame(g_iCaptainCT))
                {
                    g_iAutoSelectCountdown = -1;
                    Captains_ScheduleTakeover();
                }
                return Plugin_Handled;
            }

            // Captains keep their own seat during selection
            if (client == g_iCaptainT || client == g_iCaptainCT)
            {
                Captains_OpenClassMenuIfDead(client);
                return Plugin_Handled;
            }

            // Both captain seats are full: move to Spectator and attach first-person
            if (GetClientTeam(client) != CS_TEAM_SPECTATOR)
            {
                ChangeClientTeam(client, CS_TEAM_SPECTATOR);
            }
            int target = Captains_GetAliveCaptainTarget();
            if (target > 0)
            {
                Captains_AttachSpectatorOnce(client, target);
            }
            return Plugin_Handled;
        }

        // 2. Captain 1v1 duel phases
        if (captainFightStatus == CAPTAIN_STATUS_FIGHT_RESTART
            || captainFightStatus == CAPTAIN_STATUS_FIGHT_LIVE)
        {
            // Captains may not use auto-assign during their own fight
            if (isCaptain)
            {
                return Plugin_Stop;
            }

            if (GetClientTeam(client) != CS_TEAM_SPECTATOR)
            {
                ChangeClientTeam(client, CS_TEAM_SPECTATOR);
            }
            int target = Captains_GetAliveCaptainTarget();
            if (target > 0)
            {
                Captains_AttachSpectatorOnce(client, target);
            }
            return Plugin_Handled;
        }

        // 3. Drafting phase
        if (captainFightStatus == CAPTAIN_STATUS_DRAFTING)
        {
            // The drafting captains keep their control
            if (isCaptain)
            {
                return Plugin_Stop;
            }

            // Players already picked by the draft stay on their team
            if (GetClientTeam(client) == CS_TEAM_T || GetClientTeam(client) == CS_TEAM_CT)
            {
                PrintCaptainTeamLocked(client);
                return Plugin_Stop;
            }

            if (GetClientTeam(client) != CS_TEAM_SPECTATOR)
            {
                ChangeClientTeam(client, CS_TEAM_SPECTATOR);
            }
            CPrintToChat(client, "%s %T", PREFIX, "Wait For Draft", client);
            int target = Captains_GetAliveCaptainTarget();
            if (target > 0)
            {
                Captains_AttachSpectatorOnce(client, target);
            }
            return Plugin_Handled;
        }

        // 4. Ready check phase: teams are set, nothing to auto-assign
        if (captainFightStatus == CAPTAIN_STATUS_READY_CHECK)
        {
            PrintCaptainTeamLocked(client);
            return Plugin_Stop;
        }

        // 5. Knife round / knife vote phases
        if (captainFightStatus == CAPTAIN_STATUS_KNIFE_ROUND
            || captainFightStatus == CAPTAIN_STATUS_KNIFE_VOTE)
        {
            // Players already holding a team may not leave or switch mid-knife
            if (GetClientTeam(client) == CS_TEAM_T || GetClientTeam(client) == CS_TEAM_CT)
            {
                CPrintToChat(client, "%s %T", PREFIX, "Cannot change team", client);
                return Plugin_Stop;
            }

            if (GetClientTeam(client) != CS_TEAM_SPECTATOR)
            {
                ChangeClientTeam(client, CS_TEAM_SPECTATOR);
            }
            int target = Captains_GetAliveCaptainTarget();
            if (target > 0)
            {
                Captains_AttachSpectatorOnce(client, target);
            }
            else
            {
                target = Captains_GetFallbackSpectatorTarget(client);
                if (target > 0)
                {
                    Captains_AttachSpectatorOnce(client, target);
                }
            }
            return Plugin_Handled;
        }
    }

    /* --------------------------------------------------
     * Manual (non-auto) team requests during captain phases
     * -------------------------------------------------- */

    if (!autoAssign && captainFightStatus >= CAPTAIN_STATUS_SELECTING
        && captainFightStatus <= CAPTAIN_STATUS_KNIFE_VOTE)
    {
        // Captains during their own duel keep their seat; Spectator remains allowed
        if (isCaptain
            && (captainFightStatus == CAPTAIN_STATUS_FIGHT_RESTART
                || captainFightStatus == CAPTAIN_STATUS_FIGHT_LIVE))
        {
            char fightTeamArg[16];
            GetCmdArg(1, fightTeamArg, sizeof(fightTeamArg));
            int fightTeam = StringToInt(fightTeamArg);
            if (fightTeam == 1 || StrEqual(fightTeamArg, "spec", false) || StrEqual(fightTeamArg, "spectator", false))
            {
                return Plugin_Continue;
            }

            char translation[32];
            strcopy(translation, sizeof(translation),
                client == g_iCaptainT ? "Captain T Switch Spec" : "Captain CT Switch Spec");
            CPrintToChat(client, "%s %T", PREFIX, translation, client);
            return Plugin_Stop;
        }

        char requestedTeamArg[16];
        GetCmdArg(1, requestedTeamArg, sizeof(requestedTeamArg));

        int requestedTeam = StringToInt(requestedTeamArg);
        if (StrEqual(requestedTeamArg, "t", false) || StrEqual(requestedTeamArg, "terrorist", false))
        {
            requestedTeam = CS_TEAM_T;
        }
        else if (StrEqual(requestedTeamArg, "ct", false) || StrEqual(requestedTeamArg, "counter-terrorist", false))
        {
            requestedTeam = CS_TEAM_CT;
        }
        else if (StrEqual(requestedTeamArg, "spec", false) || StrEqual(requestedTeamArg, "spectator", false))
        {
            requestedTeam = CS_TEAM_SPECTATOR;
        }

        int currentTeam = GetClientTeam(client);

        // SELECTING: an open captain seat can be claimed manually,
        // and the seat owner may re-select their own seat
        if (captainFightStatus == CAPTAIN_STATUS_SELECTING
            && (requestedTeam == CS_TEAM_T || requestedTeam == CS_TEAM_CT))
        {
            if ((requestedTeam == CS_TEAM_T && g_iCaptainT == client)
                || (requestedTeam == CS_TEAM_CT && g_iCaptainCT == client))
            {
                return Plugin_Continue;
            }

            bool seatOpen = (requestedTeam == CS_TEAM_T) ? (g_iCaptainT == 0) : (g_iCaptainCT == 0);
            if (seatOpen)
            {
                // Allowed to take the open seat; Event_PlayerTeam assigns captaincy
                return Plugin_Continue;
            }

            PrintCaptainTeamLocked(client);
            return Plugin_Stop;
        }

        // Fighting duel: non-captains may only watch
        if ((captainFightStatus == CAPTAIN_STATUS_FIGHT_RESTART
                || captainFightStatus == CAPTAIN_STATUS_FIGHT_LIVE)
            && !isCaptain
            && (requestedTeam == CS_TEAM_T || requestedTeam == CS_TEAM_CT))
        {
            PrintCaptainTeamLocked(client);
            return Plugin_Stop;
        }

        // Draft / ready / knife phases keep everyone on their assigned team
        if (captainFightStatus >= CAPTAIN_STATUS_DRAFTING
            && captainFightStatus <= CAPTAIN_STATUS_KNIFE_VOTE)
        {
            if (requestedTeam == currentTeam)
            {
                return Plugin_Continue;
            }

            if (captainFightStatus == CAPTAIN_STATUS_DRAFTING
                && currentTeam <= CS_TEAM_SPECTATOR)
            {
                CPrintToChat(client, "%s %T", PREFIX, "Wait For Draft", client);
                return Plugin_Stop;
            }

            if (captainFightStatus == CAPTAIN_STATUS_KNIFE_ROUND
                || captainFightStatus == CAPTAIN_STATUS_KNIFE_VOTE)
            {
                CPrintToChat(client, "%s %T", PREFIX, "Cannot change team", client);
            }
            else
            {
                PrintCaptainTeamLocked(client);
            }
            return Plugin_Stop;
        }
    }

    if (!g_bCaptainsModeActive && !(g_bCaptainsChosen && !g_bCaptainsPlayed))
        return Plugin_Continue;

    char sTeam[16];
    GetCmdArg(1, sTeam, sizeof(sTeam));
    int team = StringToInt(sTeam);
    if (StrEqual(sTeam, "t", false) || StrEqual(sTeam, "terrorist", false))
    {
        team = CS_TEAM_T;
    }
    else if (StrEqual(sTeam, "ct", false) || StrEqual(sTeam, "counter-terrorist", false))
    {
        team = CS_TEAM_CT;
    }

    if (team == GetClientTeam(client) && team > CS_TEAM_SPECTATOR && IsPlayerAlive(client))
    {
        return Plugin_Stop;
    }

    if (StrEqual(sTeam, "auto", false) || StrEqual(sTeam, "0") || StrEqual(sTeam, "5") || team == 0 || team == 5)
    {
        return Plugin_Stop;
    }

    if (g_bCaptainsModeActive && g_iWinner == 0 && g_iLoser == 0 &&
        (client == g_iCaptainT || client == g_iCaptainCT))
    {
        if (team == 1)
        {
            return Plugin_Continue;
        }

        char translation[32];
        strcopy(translation, sizeof(translation),
            client == g_iCaptainT ? "Captain T Switch Spec" : "Captain CT Switch Spec");
        CPrintToChat(client, "%s %T", PREFIX, translation, client);
        return Plugin_Stop;
    }

    if (g_bCaptainsModeActive && g_iWinner != 0 && g_iLoser != 0)
    {
        if (team != 1)
        {
            CPrintToChat(client, "%s %T", PREFIX, "Wait For Draft", client);
            return Plugin_Stop;
        }
        return Plugin_Continue;
    }
    
    if (team == 1)
    {
        return Plugin_Continue;
    }
    
    int capStatus = (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;
    if (capStatus >= CAPTAIN_STATUS_SELECTING && capStatus <= CAPTAIN_STATUS_FIGHT_LIVE)
    {
        if (team == 2)
        {
            if (g_iCaptainT != 0 && g_iCaptainT != client)
            {
                if (GetClientTeam(client) != 1) ChangeClientTeam(client, 1);
                CPrintToChat(client, "%s %T", PREFIX, "Captain T in team", client);
                return Plugin_Stop;
            }
        }
        else if (team == 3)
        {
            if (g_iCaptainCT != 0 && g_iCaptainCT != client)
            {
                if (GetClientTeam(client) != 1) ChangeClientTeam(client, 1);
                CPrintToChat(client, "%s %T", PREFIX, "Captain CT in team", client);
                return Plugin_Stop;
            }
        }
    }
    
    return Plugin_Continue;
}

int Captains_GetAliveCaptainTarget()
{
    if (g_iCaptainT > 0 && IsClientInGame(g_iCaptainT) && IsPlayerAlive(g_iCaptainT))
    {
        return g_iCaptainT;
    }

    if (g_iCaptainCT > 0 && IsClientInGame(g_iCaptainCT) && IsPlayerAlive(g_iCaptainCT))
    {
        return g_iCaptainCT;
    }

    return 0;
}

int Captains_GetFallbackSpectatorTarget(int client)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i) && IsPlayerAlive(i)
            && (GetClientTeam(i) == CS_TEAM_T || GetClientTeam(i) == CS_TEAM_CT))
        {
            return i;
        }
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i)
            && (GetClientTeam(i) == CS_TEAM_T || GetClientTeam(i) == CS_TEAM_CT))
        {
            return i;
        }
    }

    return 0;
}

public Action Command_SpectateGuard(int client, const char[] command, int args)
{
    if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client))
        return Plugin_Continue;

    if (!g_cvCaptainsMod.BoolValue)
        return Plugin_Continue;

    int capStatus = (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;
    if (capStatus >= CAPTAIN_STATUS_DRAFTING && capStatus <= CAPTAIN_STATUS_KNIFE_VOTE
        && GetClientTeam(client) > CS_TEAM_SPECTATOR)
    {
        if (capStatus == CAPTAIN_STATUS_KNIFE_ROUND || capStatus == CAPTAIN_STATUS_KNIFE_VOTE)
        {
            CPrintToChat(client, "%s %T", PREFIX, "Cannot change team", client);
        }
        else
        {
            PrintCaptainTeamLocked(client);
        }
        return Plugin_Stop;
    }

    if ((capStatus == CAPTAIN_STATUS_FIGHT_RESTART || capStatus == CAPTAIN_STATUS_FIGHT_LIVE)
        && (client == g_iCaptainT || client == g_iCaptainCT))
    {
        return Plugin_Continue;
    }

    if (!g_bCaptainsModeActive && !(g_bCaptainsChosen && !g_bCaptainsPlayed))
        return Plugin_Continue;

    if (GetClientTeam(client) > 1)
    {
        if (g_bCaptainsModeActive && g_iWinner == 0 && g_iLoser == 0
            && (client == g_iCaptainT || client == g_iCaptainCT))
        {
            return Plugin_Continue;
        }

        CPrintToChat(client, "%s %T", PREFIX, "Cannot change team", client);
        return Plugin_Stop;
    }

    return Plugin_Continue;
}

public Action Command_JoinClass(int client, const char[] command, int args)
{
    int capStatus = (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;

    if (client > 0 && IsClientInGame(client) && !IsPlayerAlive(client) && GetClientTeam(client) > 1
        && (capStatus == CAPTAIN_STATUS_SELECTING || capStatus == CAPTAIN_STATUS_DRAFTING))
    {
        CreateTimer(0.2, Timer_RespawnOnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
    }
    return Plugin_Continue;
}

public Action Timer_RespawnOnClassChosen(Handle timer, any userid)
{
    int capStatus = (g_cvCaptainStatus != null ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE);
    if (capStatus != CAPTAIN_STATUS_SELECTING && capStatus != CAPTAIN_STATUS_DRAFTING)
    {
        return Plugin_Stop;
    }

    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client) && !IsPlayerAlive(client) && GetClientTeam(client) > 1)
    {
        CS_RespawnPlayer(client);
    }
    return Plugin_Stop;
}

public Action Command_Say(int client, const char[] command, int args)
{
    if (client <= 0 || !IsClientInGame(client) || (!g_bReadyPhaseActive && !g_bHalfReadyActive))
    {
        return Plugin_Continue;
    }

    char text[32];
    GetCmdArg(1, text, sizeof(text));
    StripQuotes(text);

    if (StrEqual(text, "!ready", false) || StrEqual(text, "!r", false)
        || StrEqual(text, "/ready", false) || StrEqual(text, "/r", false)
        || StrEqual(text, ".ready", false) || StrEqual(text, ".r", false))
    {
        if (GetClientTeam(client) > 1)
        {
            if (!g_bPlayerReady[client])
            {
                char name[MAX_NAME_LENGTH];
                GetClientName(client, name, sizeof(name));
                CPrintToChatAll("%s %t", PREFIX, "Player Is Ready", name);

                g_bPlayerReady[client] = true;
                SyncCoreReadyPanel(client, true);
            }

            CancelClientMenu(client);
            OpenInfoPanelDelayed(client);

            if (g_bHalfReadyActive) CheckAndStartSecondHalf();
            else CheckAndLaunchKnifeRound();

            return Plugin_Handled;
        }
    }

    return Plugin_Continue;
}

public Action Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    int oldteam = event.GetInt("oldteam");
    int team = event.GetInt("team");
    
    if (!g_cvCaptainsMod.BoolValue || client <= 0 || !IsClientInGame(client))
        return Plugin_Continue;

    if (team <= CS_TEAM_SPECTATOR && Captains_IsDraftCaptain(client))
    {
        Captains_CancelDraftForCaptainDeparture(client);
        return Plugin_Continue;
    }

    if (team == CS_TEAM_SPECTATOR)
    {
        g_bSpectatorAttached[client] = false;
        RequestFrame(Frame_QueueCaptainSpectatorCamera, GetClientUserId(client));
    }

    bool captainPhaseActive = g_bCaptainsModeActive || (g_bCaptainsChosen && !g_bCaptainsPlayed);
    if (oldteam == 2 && g_iCaptainT == client && team != 2 &&
        !(team == 1 && captainPhaseActive)) g_iCaptainT = 0;
    if (oldteam == 3 && g_iCaptainCT == client && team != 3 &&
        !(team == 1 && captainPhaseActive)) g_iCaptainCT = 0;
        
    if (!g_bCaptainsModeActive)
    {
        if (g_bCaptainsChosen && !g_bCaptainsPlayed && team == 1 && g_iWinner != 0 && g_iLoser != 0)
        {
            Captains_ResumePicking();
        }
        return Plugin_Continue;
    }
        
    if (team == 2)
    {
        if (g_iCaptainT == 0 && g_iCaptainCT != client)
        {
            g_iCaptainT = client;
            if (g_iCaptainCT != 0 && g_iCaptainCT != client)
            {
                g_iAutoSelectCountdown = -1;
                Captains_ScheduleTakeover();
            }
        }
    }
    else if (team == 3)
    {
        if (g_iCaptainCT == 0 && g_iCaptainT != client)
        {
            g_iCaptainCT = client;
            if (g_iCaptainT != 0 && g_iCaptainT != client)
            {
                g_iAutoSelectCountdown = -1;
                Captains_ScheduleTakeover();
            }
        }
    }
    else
    {
        if (Captains_HandleCaptainAbandon(client))
        {
            return Plugin_Continue;
        }

        if ((oldteam == 2 || oldteam == 3) && g_iWinner == 0 && g_iLoser == 0
            && (g_iCaptainT == 0 || g_iCaptainCT == 0) && g_iAutoSelectCountdown == -1)
        {
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
            SetCaptainStatus(CAPTAIN_STATUS_SELECTING);
            CPrintToChatAll("%s %t", PREFIX, "Captain Left Fight");
        }

        if ((g_bCaptainsModeActive && !g_bCaptainsChosen) || (g_bCaptainsChosen && !g_bCaptainsPlayed && g_iWinner != 0 && g_iLoser != 0))
        {
            if (g_iWinner == client || g_iLoser == client)
            {
                Captains_ResetState();
                CheckCaptainActivation();
                return Plugin_Continue;
            }
        }
        
        if (g_iCaptainT == client && g_bCaptainsModeActive)
        {
            g_iCaptainT = 0;
            g_bCaptainsChosen = false;
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
            SetCaptainStatus(CAPTAIN_STATUS_SELECTING);
        }
        if (g_iCaptainCT == client && g_bCaptainsModeActive)
        {
            g_iCaptainCT = 0;
            g_bCaptainsChosen = false;
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
            SetCaptainStatus(CAPTAIN_STATUS_SELECTING);
        }
    }
    return Plugin_Continue;
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (client <= 0 || !IsClientInGame(client)) return;

    if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
    {
        SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", -1);
    }
    if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
    {
        SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
    }
    if (HasEntProp(client, Prop_Send, "m_hRagdoll"))
    {
        int ragdoll = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
        if (ragdoll > 0 && IsValidEntity(ragdoll))
        {
            AcceptEntityInput(ragdoll, "Kill");
        }
        SetEntPropEnt(client, Prop_Send, "m_hRagdoll", -1);
    }

    if (g_bCaptainsModeActive && g_iWinner == 0 && g_iLoser == 0)
    {
        if (client != g_iCaptainT && client != g_iCaptainCT) return;

        if (g_iCaptainFightCameraTargetUserId == 0)
        {
            g_iCaptainFightCameraTargetUserId = GetClientUserId(client);
        }

        SetEntProp(client, Prop_Send, "m_iAccount", 0);

        for (int i = 1; i <= MaxClients; i++)
        {
            g_bSpectatorAttached[i] = false;
        }

        TeleportSingleCaptain(client);
        StripAndGiveKnife(client);
        RequestFrame(Frame_ReconfirmCaptainPosition, GetClientUserId(client));
        return;
    }

    if ((g_bReadyPhaseActive || g_bHalfReadyActive) && GetClientTeam(client) > 1 && !g_bPlayerReady[client])
    {
        CreateTimer(0.5, Timer_ShowReadyOnSpawn, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
    }
}

public void Frame_ReconfirmCaptainPosition(any userid)
{
    int client = GetClientOfUserId(userid);
    if (client <= 0 || !IsClientInGame(client) || !IsPlayerAlive(client) ||
        !g_bCaptainsModeActive || g_iWinner != 0 || g_iLoser != 0 ||
        (client != g_iCaptainT && client != g_iCaptainCT))
    {
        return;
    }

    TeleportSingleCaptain(client);

    int captainStatus = (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;
    if (captainStatus >= CAPTAIN_STATUS_SELECTING && captainStatus <= CAPTAIN_STATUS_FIGHT_LIVE)
    {
        Captains_QueueFightSpectatorCamera();
    }
}

public Action Timer_ShowReadyOnSpawn(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client) && IsPlayerAlive(client) && (g_bReadyPhaseActive || g_bHalfReadyActive) && !g_bPlayerReady[client])
    {
        ShowCaptainReadyMenu(client);
    }
    return Plugin_Stop;
}

void RealignCaptains()
{
    TeleportSingleCaptain(g_iCaptainT);
    TeleportSingleCaptain(g_iCaptainCT);
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_bCaptainsModeActive || g_iWinner != 0 || g_iLoser != 0) return;

    ServerCommand("mp_fadetoblack 0");

    if (g_iCaptainT > 0 && IsClientInGame(g_iCaptainT))
    {
        SetEntProp(g_iCaptainT, Prop_Send, "m_iAccount", 0);
    }
    if (g_iCaptainCT > 0 && IsClientInGame(g_iCaptainCT))
    {
        SetEntProp(g_iCaptainCT, Prop_Send, "m_iAccount", 0);
    }

    g_iFightRound++;
    RealignCaptains();
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_bCaptainsModeActive || g_bCaptainsChosen || !g_b1v1FightLive)
        return;
        
    int client = GetClientOfUserId(event.GetInt("userid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));

    if (g_iWinner != 0 || g_iCaptainT == 0 || g_iCaptainCT == 0 || g_iCaptainT == g_iCaptainCT)
        return;

    if (client <= 0 || (client != g_iCaptainT && client != g_iCaptainCT))
        return;

    if (GetClientTeam(client) <= 1)
    {
        Captains_HandleCaptainAbandon(client);
        return;
    }

    DataPack dp;
    CreateDataTimer(0.1, Timer_ResolveDuelDeath, dp, TIMER_FLAG_NO_MAPCHANGE);
    dp.WriteCell(client);
    dp.WriteCell(attacker);
}

/* Timer_ResolveDuelDeath */

public Action Timer_ResolveDuelDeath(Handle timer, DataPack dp)
{
    dp.Reset();
    int client = dp.ReadCell();
    int attacker = dp.ReadCell();

    if (!g_bCaptainsModeActive || g_bCaptainsChosen || !g_b1v1FightLive || g_iWinner != 0)
    {
        return Plugin_Stop;
    }

    if (client <= 0 || !IsClientInGame(client) || GetClientTeam(client) <= 1 || (client != g_iCaptainT && client != g_iCaptainCT))
    {
        return Plugin_Stop;
    }

    int opponent = (client == g_iCaptainT) ? g_iCaptainCT : g_iCaptainT;
    if (opponent <= 0 || !IsClientInGame(opponent) || GetClientTeam(opponent) <= 1)
    {
        return Plugin_Stop;
    }

    if (attacker > 0 && attacker != client && (attacker == g_iCaptainT || attacker == g_iCaptainCT))
        g_iWinner = attacker;
    else
        g_iWinner = opponent;

    g_iLoser = client;

    SetCaptainStatus(CAPTAIN_STATUS_DRAFTING);
    DisplayPlayersToClient(g_iWinner);
    return Plugin_Stop;
}

void StripAndGiveKnife(int client)
{
    if (client <= 0 || !IsClientInGame(client) || !IsPlayerAlive(client)) return;

    for (int i = 0; i < 5; i++)
    {
        if (i == 2 || i == 4) continue;
        int weapon = -1;
        while ((weapon = GetPlayerWeaponSlot(client, i)) != -1)
        {
            RemovePlayerItem(client, weapon);
            AcceptEntityInput(weapon, "Kill");
        }
    }

    int knife = GetPlayerWeaponSlot(client, 2);
    if (knife == -1 || !IsValidEntity(knife)) knife = GivePlayerItem(client, "weapon_knife");

    if (knife != -1 && IsValidEntity(knife))
    {
        EquipPlayerWeapon(client, knife);
        float now = GetGameTime();
        SetEntPropFloat(client, Prop_Send, "m_flNextAttack", now);
    }
    
    SetEntProp(client, Prop_Send, "m_iAccount", 0);
    FakeClientCommand(client, "use weapon_knife");
}

public Action Timer_ForceMoneyZero(Handle timer, int userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client)) SetEntProp(client, Prop_Send, "m_iAccount", 0);
    return Plugin_Stop;
}

void DisplayPlayersToClient(int client)
{
    if (client == 0 || !IsClientInGame(client)) return;

    g_iLastChoose = client;

    char buffer[128];
    int count = FillSpectatorKeys();
    int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
    int inGameCount = GetClientCountTeam(2) + GetClientCountTeam(3);

    if (count == 0 || inGameCount >= minReady)
    {
        if (inGameCount < minReady)
        {
            g_bCaptainsModeActive = false;
            g_bCaptainsChosen = true;
            if (g_cvCaptainsFightActive != null) g_cvCaptainsFightActive.BoolValue = false;
        }
        else Captains_StartMatchPhase();
        return;
    }

    Panel panel = new Panel();
    Format(buffer, sizeof(buffer), "%T", "SelectPlayer", client);
    panel.SetTitle(buffer);
    panel.DrawText("------------------------");

    for (int k = 0; k < g_iPickCount; k++)
    {
        int target = GetClientOfUserId(g_iPickUserId[k]);
        if (target > 0 && IsClientInGame(target))
        {
            char name[MAX_NAME_LENGTH];
            GetClientName(target, name, sizeof(name));
            panel.DrawItem(name);
        }
    }

    panel.Send(client, Handler_SelectPlayer, MENU_TIME_FOREVER);
    delete panel;

    CreateTimer(4.0, Timer_ReopenMenu, GetClientUserId(client));
}

int FillSpectatorKeys()
{
    g_iPickCount = 0;
    for (int i = 1; i <= MaxClients && g_iPickCount < 9; i++)
    {
        if (i != g_iLastChoose && IsClientInGame(i) && GetClientTeam(i) <= 1 &&
            !IsFakeClient(i))
        {
            g_iPickUserId[g_iPickCount] = GetClientUserId(i);
            g_iPickCount++;
        }
    }
    return g_iPickCount;
}

public Action Timer_ReopenMenu(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client == 0 || client != g_iLastChoose || g_bCaptainsChosen) return Plugin_Stop;
    DisplayPlayersToClient(client);
    return Plugin_Stop;
}

void Captains_ResumePicking()
{
    if (g_hReadyTimer != null) { delete g_hReadyTimer; g_hReadyTimer = null; }
    
    g_bCaptainsChosen = false;
    g_bCaptainsModeActive = true;
    
    for (int i = 1; i <= MaxClients; i++)
        if (IsClientInGame(i) && !IsFakeClient(i)) CancelClientMenu(i);
    
    int winner_team = GetClientTeam(g_iWinner);
    int looser_team = GetClientTeam(g_iLoser);
    int winner_count = GetClientCountTeam(winner_team);
    int looser_count = GetClientCountTeam(looser_team);
    
    if (looser_count < winner_count) DisplayPlayersToClient(g_iLoser);
    else DisplayPlayersToClient(g_iWinner);
}

public int Handler_SelectPlayer(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        if (param2 < 1 || param2 > g_iPickCount) return 0;

        int target = GetClientOfUserId(g_iPickUserId[param2 - 1]);
        
        if (target == 0 || !IsClientInGame(target))
        {
            CPrintToChat(param1, "%s %T", PREFIX, "Player left the game", param1);
            DisplayPlayersToClient(param1);
            return 0;
        }
        
        int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
        if (GetClientCountTeam(2) + GetClientCountTeam(3) + 1 < minReady)
            Captains_CheckTeams(param1, target);
        else
        {
            if (GetClientCountTeam(2) > GetClientCountTeam(3)) ForcePlayerTeamAndSpawn(target, 3);
            else ForcePlayerTeamAndSpawn(target, 2);
            Captains_StartMatchPhase();
        }
    }
    return 0;
}

void Captains_CheckTeams(int chooser, int target)
{
    int looser_team = GetClientTeam(g_iLoser);
    int looser_count = GetClientCountTeam(looser_team);
    int winner_team = GetClientTeam(g_iWinner);
    int winner_count = GetClientCountTeam(winner_team);
    
    if (g_iWinner == chooser)
    {
        if (looser_count < winner_count) { DisplayPlayersToClient(g_iLoser); return; }
        ForcePlayerTeamAndSpawn(target, winner_team);
        winner_count++;
        
        if (looser_count < winner_count) DisplayPlayersToClient(g_iLoser);
        else DisplayPlayersToClient(g_iWinner);
    }
    else if (g_iLoser == chooser)
    {
        if (looser_count >= winner_count) { DisplayPlayersToClient(g_iWinner); return; }
        ForcePlayerTeamAndSpawn(target, looser_team);
        looser_count++;
        
        if (looser_count < winner_count) DisplayPlayersToClient(g_iLoser);
        else DisplayPlayersToClient(g_iWinner);
    }
}

int GetClientCountTeam(int team)
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) == team) count++;
    return count;
}

int GetRealClientCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
        if (IsClientInGame(i) && !IsFakeClient(i)) count++;
    return count;
}

public Action Command_TeamName(int client, int args)
{
    if (client == 0 || !IsClientInGame(client)) return Plugin_Handled;

    if (!g_bCaptainsPlayed)
    {
        CPrintToChat(client, "%s %T", PREFIX, "Team Name Not Live", client);
        return Plugin_Handled;
    }

    bool bCaptain = (client == g_iCaptainT || client == g_iCaptainCT);
    bool bActingCaptain = (g_iCaptainT == 0 && GetClientTeam(client) == 2)
                       || (g_iCaptainCT == 0 && GetClientTeam(client) == 3);

    if (!bCaptain && !bActingCaptain)
    {
        CPrintToChat(client, "%s %T", PREFIX, "Team Name Only Captains", client);
        return Plugin_Handled;
    }

    if (args < 1)
    {
        CPrintToChat(client, "%s %T", PREFIX, "Team Name Usage", client);
        return Plugin_Handled;
    }

    char name[64];
    GetCmdArgString(name, sizeof(name));
    StripQuotes(name);
    TrimString(name);
    if (name[0] == '\0' || strlen(name) > 20)
    {
        CPrintToChat(client, "%s Team names must contain 1 to 20 characters.", PREFIX);
        return Plugin_Handled;
    }

    int team = GetClientTeam(client);
    if (team == 2)
    {
        if (g_cvTeamT == null)
        {
            CPrintToChat(client, "%s WarMod team-name cvar wm_t is unavailable.", PREFIX);
            return Plugin_Handled;
        }
        g_cvTeamT.SetString(name);
        CPrintToChatAll("%s %t", PREFIX, "Team Name Set T", name);
    }
    else if (team == 3)
    {
        if (g_cvTeamCT == null)
        {
            CPrintToChat(client, "%s WarMod team-name cvar wm_ct is unavailable.", PREFIX);
            return Plugin_Handled;
        }
        g_cvTeamCT.SetString(name);
        CPrintToChatAll("%s %t", PREFIX, "Team Name Set CT", name);
    }
    return Plugin_Handled;
}

public Action Command_AdminCancelMatch(int client, const char[] command, int argc)
{
    g_bMatchFinished = false;
    g_bCaptainsPlayed = false;
    Captains_ResetState();

    if (g_cvCaptainsMod.BoolValue)
    {
        Captains_SetCoreReadySystem(false);
    }
    return Plugin_Continue;
}

public void OnResetMatch() 
{ 
    if (!g_bMatchFinished)
    {
        g_bCaptainsPlayed = false;
    }
    Captains_ResetState(); 
}

public void OnEndMatch()
{
    g_bMatchFinished = true;
    g_bCaptainsPlayed = true;
    Captains_ResetState();
}

public void Warmod_OnWarmup()
{
    Captains_ResetState();

    if (g_bMatchFinished || g_bCaptainsPlayed)
    {
        return;
    }

    if (g_cvCaptainsMod.BoolValue)
    {
        Captains_SetCoreReadySystem(false);
        Captains_ScheduleActivationCheck();
    }
}

public void Warmod_OnMatchCancelled() 
{ 
    if (g_bMatchFinished)
    {
        Captains_ResetState();
        return;
    }

    g_bMatchFinished = false;
    g_bCaptainsPlayed = false;
    Captains_ResetState(); 

    if (g_cvCaptainsMod.BoolValue)
    {
        Captains_SetCoreReadySystem(false);
    }
}

public void Warmod_OnLaunchWarmup()
{
    g_bMatchFinished = false;
    g_bCaptainsPlayed = false;
    Captains_ResetState();

    if (g_cvCaptainsMod.BoolValue)
    {
        Captains_SetCoreReadySystem(false);
        Captains_ScheduleActivationCheck();
    }
}

void Captains_ScheduleActivationCheck()
{
    if (g_hActivationTimer != null)
    {
        delete g_hActivationTimer;
        g_hActivationTimer = null;
    }
    g_hActivationTimer = CreateTimer(1.0, Timer_CheckActivationDelayed, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_CheckActivationDelayed(Handle timer)
{
    g_hActivationTimer = null;

    if (!g_bCaptainDraftAbandonPending
        && !g_bCaptainsModeActive && !g_bCaptainsChosen && !g_bCaptainsPlayed && !g_bMatchFinished)
    {
        CheckCaptainActivation();
    }
    return Plugin_Stop;
}

bool Captains_IsDraftCaptain(int client)
{
    int captainStatus = (g_cvCaptainStatus != null) ? g_cvCaptainStatus.IntValue : CAPTAIN_STATUS_IDLE;
    return captainStatus == CAPTAIN_STATUS_DRAFTING
        && !g_bCaptainsPlayed
        && (client == g_iCaptainT || client == g_iCaptainCT
            || client == g_iWinner || client == g_iLoser);
}

void Captains_CancelDraftForCaptainDeparture(int client)
{
    if (g_bCaptainDraftAbandonPending || !Captains_IsDraftCaptain(client))
    {
        return;
    }

    g_bCaptainDraftAbandonPending = true;
    Captains_ResetState();
    Captains_SetCoreReadySystem(false);
    if (TranslationPhraseExists("Captain Draft Restart"))
    {
        CPrintToChatAll("%s %t", PREFIX, "Captain Draft Restart");
    }
    else
    {
        CPrintToChatAll("%s {white}A captain has left the draft - returning to warmup to select new captains!", PREFIX);
    }
    RequestFrame(Frame_ReturnToWarmupAfterDraftAbandon);
}

public void Frame_ReturnToWarmupAfterDraftAbandon(any data)
{
    if (!g_bCaptainDraftAbandonPending)
    {
        return;
    }

    if (GetFeatureStatus(FeatureType_Native, "Warmod_LaunchWarmup") != FeatureStatus_Available)
    {
        LogError("Cannot restart captain selection after a draft captain left: Warmod_LaunchWarmup is unavailable.");
        return;
    }

    g_bCaptainDraftAbandonPending = false;
    Warmod_LaunchWarmup();
}

public void OnLiveOn3() { Captains_OnMatchStart(); }
public void Warmod_OnLiveStarting() { Captains_OnMatchStart(); }
public void OnHalfTime() { Captains_OnHalfTime(); }
public void OnResetHalf() { Captains_ClearHalfReady(); }

void Captains_OnMatchStart()
{
    g_bCaptainsPlayed = true;
    g_bCaptainsModeActive = false;
    g_bCaptainsChosen = false;
    g_bKnifeRoundInProgress = false;
    g_bReadyPhaseActive = false;
    g_bHalfReadyActive = false;
    if (g_hHalfStart != null) { delete g_hHalfStart; g_hHalfStart = null; }
    if (g_cvCaptainsFightActive != null) g_cvCaptainsFightActive.BoolValue = false;
    SetCaptainStatus(CAPTAIN_STATUS_IDLE);
    if (g_hReadyTimer != null) { delete g_hReadyTimer; g_hReadyTimer = null; }
}

void Captains_StartMatchPhase()
{
    if (g_bCaptainsChosen || g_bReadyPhaseActive)
    {
        return;
    }

    g_bCaptainsModeActive = false;
    g_bCaptainsChosen = true;

    if (g_cvCaptainsFightActive != null) g_cvCaptainsFightActive.BoolValue = false;

    if (g_cvMaxPlayers != null && g_cvMaxPlayers.IntValue == 2
        && g_iWinner > 0 && IsClientInGame(g_iWinner)
        && (GetClientTeam(g_iWinner) == CS_TEAM_T || GetClientTeam(g_iWinner) == CS_TEAM_CT))
    {
        StartCaptainWinnerSideChoice();
        return;
    }

    CreateTimer(CAPTAIN_READY_PANEL_DELAY, Timer_StartReadyPhaseDelay, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_StartReadyPhaseDelay(Handle timer)
{
    StartCaptainReadyPanel();
    return Plugin_Stop;
}

void StartCaptainReadyPanel()
{
    g_bReadyPhaseActive = true;
    g_iReadyCountdown = 30;
    SetCaptainStatus(CAPTAIN_STATUS_READY_CHECK);

    for (int i = 1; i <= MaxClients; i++)
    {
        g_bPlayerReady[i] = false;
        g_iReadyRepromptTicks[i] = 0;
        g_bReadyPromptShown[i] = false;
        SyncCoreReadyPanel(i, false);
    }

    Captains_HandoverToCoreReady();

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
        {
            CancelClientMenu(i);
            ShowCaptainReadyMenu(i);
        }
    }

    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }
    g_hReadyTimer = CreateTimer(1.0, Timer_ReadyCountdownCheck, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

void Captains_OnHalfTime()
{
    if (!g_cvCaptainsMod.BoolValue) return;

    if (GetFeatureStatus(FeatureType_Native, "Warmod_IsOvertime") == FeatureStatus_Available
        && GetFeatureStatus(FeatureType_Native, "Warmod_IsHalfTime") == FeatureStatus_Available
        && Warmod_IsOvertime() && !Warmod_IsHalfTime())
    {
        Captains_SetCoreReadySystem(false);
        return;
    }

    if (g_cvHalfReady == null) g_cvHalfReady = FindConVar("wm_captain_half_ready");

    if (g_cvHalfReady == null || !g_cvHalfReady.BoolValue)
    {
        Captains_SetCoreReadySystem(false);
        return;
    }

    if (g_bReadyPhaseActive || g_bHalfReadyActive) return;

    g_bHalfReadyActive = true;

    Captains_CancelHalfAutoLive();

    Captains_SetCoreReadySystem(true);

    if (g_hHalfStart != null) { delete g_hHalfStart; g_hHalfStart = null; }
    g_hHalfStart = CreateTimer(3.0, Timer_StartHalfReadyPanel, _, TIMER_FLAG_NO_MAPCHANGE);
}

bool Captains_CancelHalfAutoLive()
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_CancelHalfAutoLive") != FeatureStatus_Available)
        return false;

    Warmod_CancelHalfAutoLive();
    return true;
}

public Action Timer_StartHalfReadyPanel(Handle timer)
{
    g_hHalfStart = null;

    if (!g_bHalfReadyActive) return Plugin_Stop;

    StartHalfReadyPanel();
    return Plugin_Stop;
}

void StartHalfReadyPanel()
{
    g_iReadyCountdown = 30;
    SetCaptainStatus(CAPTAIN_STATUS_HALFTIME_READY);

    for (int i = 1; i <= MaxClients; i++)
    {
        g_bPlayerReady[i] = false;
        g_iReadyRepromptTicks[i] = 0;
        g_bReadyPromptShown[i] = false;
        SyncCoreReadyPanel(i, false);
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
        {
            CancelClientMenu(i);
            ShowCaptainReadyMenu(i);
        }
    }

    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }
    g_hReadyTimer = CreateTimer(1.0, Timer_ReadyCountdownCheck, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

bool Captains_SetCoreReadySystem(bool enable)
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_SetReadySystem") != FeatureStatus_Available)
        return false;

    Warmod_SetReadySystem(enable);
    return true;
}

bool Captains_IsCoreReadySystemOn()
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_IsReadySystemEnabled") != FeatureStatus_Available)
        return false;

    return Warmod_IsReadySystemEnabled();
}

void Captains_HandoverToCoreReady()
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_SetReadySystem") != FeatureStatus_Available) return;

    Captains_SetCoreReadySystem(true);

    if (Captains_IsCoreReadySystemOn())
    {
        CPrintToChatAll("%s %t", PREFIX, "Ready Phase Handover");
    }
}

void SyncCoreReadyPanel(int client, bool ready)
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_SetPlayerReady") == FeatureStatus_Available)
    {
        Warmod_SetPlayerReady(client, ready);
    }
}

void OpenInfoPanelDelayed(int client)
{
    if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client)) return;

    CreateTimer(0.1, Timer_DisplayInfoPanel, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_DisplayInfoPanel(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client)) return Plugin_Stop;

    if (GetFeatureStatus(FeatureType_Native, "Warmod_ShowInfo") == FeatureStatus_Available)
    {
        Warmod_ShowInfo(client);
    }
    else
    {
        FakeClientCommand(client, "say !info");
    }
    return Plugin_Stop;
}

void Captains_CloseClassVGUIPanels(int client)
{
    if (client <= 0 || !IsClientInGame(client)) return;

    KeyValues kv = new KeyValues("data");
    ShowVGUIPanel(client, "class_ter", kv, false);
    ShowVGUIPanel(client, "class_ct",  kv, false);
    ShowVGUIPanel(client, "team",      kv, false);
    delete kv;
}

void ShowCaptainReadyMenu(int client)
{
    if (client <= 0 || !IsClientInGame(client)) return;
    if (g_bPlayerReady[client] || g_bReadyPromptShown[client]) return;

    if (!IsPlayerAlive(client)) return;

    g_bReadyPromptShown[client] = true;

    Captains_CloseClassVGUIPanels(client);

    Panel panel = new Panel();

    char buffer[128];
    Format(buffer, sizeof(buffer), "%T", "ReadyMenu_Title", client);
    panel.SetTitle(buffer);

    panel.DrawText("--------------------------------");

    Format(buffer, sizeof(buffer), "%T", "ReadyMenu_Accept", client);
    panel.DrawItem(buffer);

    Format(buffer, sizeof(buffer), "%T", "ReadyMenu_Decline", client);
    panel.DrawItem(buffer);

    panel.DrawText("--------------------------------");

    panel.Send(client, Handler_CaptainReadyMenu, MENU_TIME_FOREVER);
    delete panel;
}

public int Handler_CaptainReadyMenu(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select && (g_bReadyPhaseActive || g_bHalfReadyActive))
    {
        g_iReadyRepromptTicks[param1] = 0;


        if (param2 == 1)
        {
            if (!g_bPlayerReady[param1])
            {
                char name[MAX_NAME_LENGTH];
                GetClientName(param1, name, sizeof(name));
                CPrintToChatAll("%s %t", PREFIX, "Player Is Ready", name);

                g_bPlayerReady[param1] = true;
                SyncCoreReadyPanel(param1, true);
                CancelClientMenu(param1);
                OpenInfoPanelDelayed(param1);
            }
            else
            {
                CancelClientMenu(param1);
                OpenInfoPanelDelayed(param1);
            }

            if (g_bHalfReadyActive) CheckAndStartSecondHalf();
            else CheckAndLaunchKnifeRound();
        }
        else if (param2 == 2)
        {
            char name[MAX_NAME_LENGTH];
            GetClientName(param1, name, sizeof(name));
            CPrintToChatAll("%s %t", PREFIX, "Player Is Unready", name);

            if (g_bPlayerReady[param1])
            {
                g_bPlayerReady[param1] = false;
                SyncCoreReadyPanel(param1, false);
            }

            CancelClientMenu(param1);
            g_iReadyRepromptTicks[param1] = 10;
        }
    }
    else if (action == MenuAction_Cancel && (g_bReadyPhaseActive || g_bHalfReadyActive))
    {
        if (!g_bPlayerReady[param1])
        {
            g_iReadyRepromptTicks[param1] = 10;
        }
    }
    return 0;
}

public void Warmod_OnPlayerReady(int client, bool ready)
{
    if (client <= 0 || !IsClientInGame(client)) return;
    if (!g_bReadyPhaseActive && !g_bHalfReadyActive) return;

    if (g_bPlayerReady[client] == ready) return;

    g_bPlayerReady[client] = ready;

    if (ready)
    {
        g_iReadyRepromptTicks[client] = 0;
        CancelClientMenu(client);
        OpenInfoPanelDelayed(client);

        if (g_bHalfReadyActive) CheckAndStartSecondHalf();
        else CheckAndLaunchKnifeRound();
    }
    else
    {
        CancelClientMenu(client);
        g_iReadyRepromptTicks[client] = CAPTAIN_READY_REPROMPT_SECONDS;
    }
}

public Action Timer_ReadyCountdownCheck(Handle timer)
{
    bool phaseActive = (g_bReadyPhaseActive || g_bHalfReadyActive);

    if (phaseActive && CheckAllPlayersReady())
    {
        if (g_bHalfReadyActive) CheckAndStartSecondHalf();
        else CheckAndLaunchKnifeRound();
        g_hReadyTimer = null;
        return Plugin_Stop;
    }

    if (g_iReadyCountdown > 0)
    {
        g_iReadyCountdown--;
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (!phaseActive)
        {
            g_iReadyRepromptTicks[i] = 0;
            g_bReadyPromptShown[i] = false;
            continue;
        }

        if (!IsClientInGame(i) || IsFakeClient(i) || GetClientTeam(i) <= 1 || g_bPlayerReady[i] || !IsPlayerAlive(i))
        {
            g_iReadyRepromptTicks[i] = 0;
            continue;
        }

        if (!g_bReadyPromptShown[i])
        {
            g_iReadyRepromptTicks[i] = CAPTAIN_READY_REPROMPT_SECONDS;
            ShowCaptainReadyMenu(i);
            continue;
        }

        if (g_iReadyRepromptTicks[i] > 0)
        {
            g_iReadyRepromptTicks[i]--;
        }

        if (g_iReadyRepromptTicks[i] <= 0)
        {
            g_iReadyRepromptTicks[i] = CAPTAIN_READY_REPROMPT_SECONDS;
            g_bReadyPromptShown[i] = false;
            ShowCaptainReadyMenu(i);
        }
    }

    return Plugin_Continue;
}

bool CheckAllPlayersReady()
{
    int required = 0;
    int ready = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
        {
            required++;
            if (g_bPlayerReady[i]) ready++;
        }
    }

    int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;

    if (required < minReady)
    {
        return false;
    }

    return (ready >= required);
}

void CheckAndLaunchKnifeRound()
{
    if (!g_bReadyPhaseActive || g_bKnifeRoundInProgress)
    {
        return;
    }

    if (CheckAllPlayersReady())
    {
        if (g_cvMaxPlayers == null)
        {
            g_cvMaxPlayers = FindConVar("wm_max_players");
        }

        if (g_cvMaxPlayers != null && g_cvMaxPlayers.IntValue == 2
            && g_iWinner > 0 && IsClientInGame(g_iWinner)
            && (GetClientTeam(g_iWinner) == CS_TEAM_T || GetClientTeam(g_iWinner) == CS_TEAM_CT))
        {
            StartCaptainWinnerSideChoice();
            return;
        }

        StartKnifeRoundDirectly();
    }
}

void CheckAndStartSecondHalf()
{
    if (!g_bHalfReadyActive)
    {
        return;
    }

    if (CheckAllPlayersReady())
    {
        g_bHalfReadyActive = false;
        Captains_StartSecondHalfGoLive();
    }
}

void Captains_StartSecondHalfGoLive()
{
    g_bHalfReadyActive = false;

    if (g_hHalfStart != null) { delete g_hHalfStart; g_hHalfStart = null; }

    Captains_SetCoreReadySystem(false);

    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i)) CancelClientMenu(i);
    }

    CPrintToChatAll("%s %t", PREFIX, "Half All Ready");

    SetCaptainStatus(CAPTAIN_STATUS_IDLE);
    Captains_ForceCoreLive();
}

void Captains_ForceCoreLive()
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_ForceLive") == FeatureStatus_Available)
    {
        Warmod_ForceLive();
        return;
    }

    ServerCommand("forcestart");
}

void Captains_ClearHalfReady()
{
    bool wasActive = g_bHalfReadyActive;
    g_bHalfReadyActive = false;

    if (g_hHalfStart != null) { delete g_hHalfStart; g_hHalfStart = null; }

    if (wasActive && !g_bReadyPhaseActive && g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }
}

void Captains_EndReadyPhase()
{
    g_bReadyPhaseActive = false;

    Captains_SetCoreReadySystem(false);

    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i)) CancelClientMenu(i);
    }
}

void StartCaptainWinnerSideChoice()
{
    Captains_EndReadyPhase();

    SetCaptainStatus(CAPTAIN_STATUS_KNIFE_VOTE);
    if (TranslationPhraseExists("Captain 1v1 Choose Side"))
    {
        CPrintToChatAll("%s %t", PREFIX, "Captain 1v1 Choose Side");
    }
    else
    {
        CPrintToChatAll("%s {white}The 1v1 duel winner is choosing the starting side...", PREFIX);
    }
    CreateTimer(1.0, Timer_ShowCaptainWinnerSideChoice, GetClientUserId(g_iWinner), TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_ShowCaptainWinnerSideChoice(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && client == g_iWinner && IsClientInGame(client)
        && g_cvCaptainStatus != null && g_cvCaptainStatus.IntValue == CAPTAIN_STATUS_KNIFE_VOTE)
    {
        ShowVoteMenu(client);
    }

    return Plugin_Stop;
}

void StartKnifeRoundDirectly()
{
    Captains_EndReadyPhase();

    g_bKnifeRoundInProgress = true;

    SetCaptainStatus(CAPTAIN_STATUS_KNIFE_ROUND);
    ServerCommand("ko3");
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    if (g_bCaptainsChosen && !g_bCaptainsPlayed && g_bKnifeRoundInProgress)
    {
        int winner = event.GetInt("winner");
        if (winner == 2 || winner == 3)
        {
            g_bKnifeRoundInProgress = false;
            if (g_hKnifeVoteTimer != null) { delete g_hKnifeVoteTimer; g_hKnifeVoteTimer = null; }
            g_hKnifeVoteTimer = CreateTimer(2.0, Timer_DelayKnifeVote, winner);
        }
    }
}

public Action Timer_DelayKnifeVote(Handle timer, any winner)
{
    g_hKnifeVoteTimer = null;
    if (!g_bCaptainsChosen || g_bCaptainsPlayed)
    {
        return Plugin_Stop;
    }

    int captain = 0;
    
    if (winner == 2 && g_iCaptainT != 0 && IsClientInGame(g_iCaptainT)) captain = g_iCaptainT;
    else if (winner == 3 && g_iCaptainCT != 0 && IsClientInGame(g_iCaptainCT)) captain = g_iCaptainCT;
    
    if (captain == 0)
    {
        for (int i = 1; i <= MaxClients; i++)
            if (IsClientInGame(i) && GetClientTeam(i) == winner && !IsFakeClient(i)) { captain = i; break; }
    }
    
    if (captain != 0) SetCaptainStatus(CAPTAIN_STATUS_KNIFE_VOTE);
    if (captain != 0) ShowVoteMenu(captain);
    else 
    { 
        CPrintToChatAll("%s %t", PREFIX, "Match Live On 3"); 
        ServerCommand("forcestart"); 
    }
    
    return Plugin_Stop;
}

void ShowVoteMenu(int client)
{
    Menu menu = new Menu(Handler_KnifeVote);
    
    char buffer[128];
    Format(buffer, sizeof(buffer), "%T", "Knife Vote Title", client);
    menu.SetTitle(buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Knife Vote Option T", client);
    menu.AddItem("T", buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Knife Vote Option CT", client);
    menu.AddItem("CT", buffer);
    
    menu.ExitButton = false;
    CancelClientMenu(client);
    menu.Display(client, MENU_TIME_FOREVER);
}

public int Handler_KnifeVote(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        if (!g_bCaptainsChosen || g_bCaptainsPlayed || GetCaptainStatus() != CAPTAIN_STATUS_KNIFE_VOTE)
        {
            return 0;
        }

        char info[16];
        menu.GetItem(param2, info, sizeof(info));
        
        int client = param1;
        int clientTeam = GetClientTeam(client);
        bool shouldSwap = false;
        
        if (StrEqual(info, "T") && clientTeam == 3)
        {
            shouldSwap = true;
        }
        else if (StrEqual(info, "CT") && clientTeam == 2)
        {
            shouldSwap = true;
        }
        
        if (shouldSwap)
        {
            CPrintToChatAll("%s %t", PREFIX, "Knife Vote Swap Chosen");
        }
        else
        {
            CPrintToChatAll("%s %t", PREFIX, "Knife Vote Stay Chosen");
        }

        if (g_hKnifeVoteTimer != null) { delete g_hKnifeVoteTimer; g_hKnifeVoteTimer = null; }
        DataPack dp;
        g_hKnifeVoteTimer = CreateDataTimer(1.0, Timer_DelayedApplySideChoice, dp, TIMER_FLAG_NO_MAPCHANGE);
        dp.WriteCell(shouldSwap);
    }
    else if (action == MenuAction_Cancel)
    {
        if (!g_bCaptainsChosen || g_bCaptainsPlayed || GetCaptainStatus() != CAPTAIN_STATUS_KNIFE_VOTE)
        {
            return 0;
        }

        if (g_hKnifeVoteTimer != null) { delete g_hKnifeVoteTimer; g_hKnifeVoteTimer = null; }
        if (param2 == MenuCancel_Interrupted)
        {
            g_hKnifeVoteTimer = CreateTimer(0.5, Timer_ReopenVoteMenu, param1);
        }
        else
        {
            CPrintToChatAll("%s %t", PREFIX, "Knife Vote Stay Chosen");
            g_hKnifeVoteTimer = CreateTimer(1.0, Timer_ForceLive);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

public Action Timer_DelayedApplySideChoice(Handle timer, DataPack dp)
{
    g_hKnifeVoteTimer = null;
    dp.Reset();
    bool shouldSwap = dp.ReadCell() != 0;

    if (!g_bCaptainsChosen || g_bCaptainsPlayed || GetCaptainStatus() != CAPTAIN_STATUS_KNIFE_VOTE)
    {
        return Plugin_Stop;
    }

    if (shouldSwap)
    {
        CS_SwapTeamsChoice();

        int temp = g_iCaptainT;
        g_iCaptainT = g_iCaptainCT;
        g_iCaptainCT = temp;
    }

    ForceLiveMatch();
    return Plugin_Stop;
}

public Action Timer_ReopenVoteMenu(Handle timer, any client)
{
    g_hKnifeVoteTimer = null;
    if (g_bCaptainsChosen && !g_bCaptainsPlayed && GetCaptainStatus() == CAPTAIN_STATUS_KNIFE_VOTE && IsClientInGame(client))
    {
        ShowVoteMenu(client);
    }
    return Plugin_Stop;
}

public Action Timer_ForceLive(Handle timer)
{
    g_hKnifeVoteTimer = null;
    if (!g_bCaptainsChosen || g_bCaptainsPlayed || GetCaptainStatus() != CAPTAIN_STATUS_KNIFE_VOTE)
    {
        return Plugin_Stop;
    }

    ForceLiveMatch();
    return Plugin_Stop;
}

void ForceLiveMatch()
{
    CPrintToChatAll("%s %t", PREFIX, "Match Live On 3");
    ServerCommand("forcestart");
}

void ForcePlayerTeamAndSpawn(int client, int team)
{
    if (client == 0 || !IsClientInGame(client)) return;
    if (GetClientTeam(client) != team) CS_SwitchTeam(client, team);

    Captains_SpawnIfDead(client);
}

/* Captains_SpawnIfDead */

void Captains_SpawnIfDead(int client)
{
    if (client <= 0 || !IsClientInGame(client)) return;
    if (GetClientTeam(client) <= 1) return;
    if (IsPlayerAlive(client)) return;

    if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
    {
        SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", -1);
    }
    if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
    {
        SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
    }
    if (HasEntProp(client, Prop_Send, "m_hRagdoll"))
    {
        int ragdoll = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
        if (ragdoll > 0 && IsValidEntity(ragdoll))
        {
            AcceptEntityInput(ragdoll, "Kill");
        }
        SetEntPropEnt(client, Prop_Send, "m_hRagdoll", -1);
    }

    CS_RespawnPlayer(client);
}

/* Captains_OpenClassMenuIfDead */

void Captains_OpenClassMenuIfDead(int client)
{
    if (client <= 0 || !IsClientInGame(client)) return;
    if (GetClientTeam(client) <= 1) return;
    if (IsPlayerAlive(client)) return;

    if (HasEntProp(client, Prop_Send, "m_iClass"))
        SetEntProp(client, Prop_Send, "m_iClass", 0);
    if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
        SetEntProp(client, Prop_Send, "m_iJoiningState", CAPTAIN_JOINSTATE_PICKING_CLASS);

    KeyValues kv = new KeyValues("data");
    if (GetClientTeam(client) == 2)
        ShowVGUIPanel(client, "class_ter", kv, true);
    else
        ShowVGUIPanel(client, "class_ct", kv, true);
    delete kv;
}

/* Captains_ReleaseUnpickedCaptain */

void Captains_ReleaseUnpickedCaptain(int client)
{
    if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client)) return;
    if (IsPlayerAlive(client)) return;
    if (GetClientTeam(client) <= 1) return;

    KeyValues kv = new KeyValues("data");
    ShowVGUIPanel(client, "class_ter", kv, false);
    ShowVGUIPanel(client, "class_ct",  kv, false);
    ShowVGUIPanel(client, "team",      kv, false);
    delete kv;

    ChangeClientTeam(client, 1);

    if (g_iCaptainT == client)  g_iCaptainT = 0;
    if (g_iCaptainCT == client) g_iCaptainCT = 0;
    g_bCaptainsChosen = false;

    if (g_iAutoSelectCountdown <= 0)
    {
        g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
    }

    SetCaptainStatus(CAPTAIN_STATUS_SELECTING);
    CPrintToChatAll("%s %t", PREFIX, "Captain Left Fight");
}

/* Captains_BeginFightSetup */

void Captains_BeginFightSetup()
{
    g_iCaptainFightCameraTargetUserId = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        g_bSpectatorAttached[i] = false;
    }

    Captains_OpenClassMenuIfDead(g_iCaptainT);
    Captains_OpenClassMenuIfDead(g_iCaptainCT);

    if (g_hFightWait != null) { delete g_hFightWait; g_hFightWait = null; }
    g_iFightWaitTicks = 0;
    g_hFightWait = CreateTimer(0.5, Timer_DelayStart1v1, _, TIMER_FLAG_NO_MAPCHANGE);
}


// ------------------------------------------------------------
// EXCLUSIVE COORDINATES TP SYSTEM (STATIC POSITIONS)
// ------------------------------------------------------------

void Captains_CalculateHeadAngles(const float fromPos[3], const float toPos[3], float angles[3])
{
    float headFrom[3], headTo[3], diff[3];
    headFrom = fromPos;
    headTo = toPos;
    headFrom[2] += 62.0;
    headTo[2] += 62.0;

    SubtractVectors(headTo, headFrom, diff);
    GetVectorAngles(diff, angles);
}

bool GetMapArenaPositions(char[] mapName, float posT[3], float angT[3], float posCT[3], float angCT[3])
{
    char path[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, path, sizeof(path), "configs/warmod_manager/Cpositions.txt");
    
    KeyValues kv = new KeyValues("CaptainPositions");
    if (!kv.ImportFromFile(path))
    {
        delete kv;
        return false;
    }
    
    if (!kv.JumpToKey(mapName))
    {
        delete kv;
        return false;
    }
    
    kv.GetVector("pos_t", posT);
    kv.GetVector("pos_ct", posCT);
    
    delete kv;

    Captains_CalculateHeadAngles(posT, posCT, angT);
    Captains_CalculateHeadAngles(posCT, posT, angCT);

    return true;
}

void TeleportSingleCaptain(int client)
{
    if (client <= 0 || !IsClientInGame(client) || !IsPlayerAlive(client)) return;

    bool bSeatT;
    if (client == g_iCaptainT) bSeatT = true;
    else if (client == g_iCaptainCT) bSeatT = false;
    else
    {
        int team = GetClientTeam(client);
        if (team != 2 && team != 3) return;
        bSeatT = (team == 2);
    }

    char mapName[64];
    GetCurrentMap(mapName, sizeof(mapName));
    float posT[3], angT[3], posCT[3], angCT[3];

    if (GetMapArenaPositions(mapName, posT, angT, posCT, angCT))
    {
        posT[2] += 30.0;
        posCT[2] += 30.0;
        float vZero[3] = {0.0, 0.0, 0.0};

        if (bSeatT)
        {
            TeleportEntity(client, posT, angT, vZero);
        }
        else
        {
            TeleportEntity(client, posCT, angCT, vZero);
        }
    }
}

/* KillFightChain */

void KillFightChain()
{
    if (g_hFight1 != null) { delete g_hFight1; g_hFight1 = null; }
    if (g_hFight2 != null) { delete g_hFight2; g_hFight2 = null; }
    if (g_hFight3 != null) { delete g_hFight3; g_hFight3 = null; }
    if (g_hFight4 != null) { delete g_hFight4; g_hFight4 = null; }
    if (g_hFightTakeover != null) { delete g_hFightTakeover; g_hFightTakeover = null; }
    if (g_hFightWait != null) { delete g_hFightWait; g_hFightWait = null; }
    g_iFightWaitTicks = 0;
}

/* Captains_ScheduleTakeover */

void Captains_ScheduleTakeover()
{
    if (!g_bCaptainsModeActive || g_iWinner != 0 || g_iLoser != 0) return;

    KillFightChain();
    g_b1v1FightLive = false;
    g_iFightRound = 0;

    g_hFightTakeover = CreateTimer(0.5, Timer_CaptainsTakeover, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_CaptainsTakeover(Handle timer)
{
    g_hFightTakeover = null;

    if (!g_bCaptainsModeActive || g_iWinner != 0 || g_iLoser != 0) return Plugin_Stop;

    int seats[2];
    seats[0] = g_iCaptainT;
    seats[1] = g_iCaptainCT;

    for (int i = 0; i < 2; i++)
    {
        int c = seats[i];
        if (c <= 0 || !IsClientInGame(c)) continue;

        StripAndGiveKnife(c);
        CreateTimer(0.1, Timer_ForceMoneyZero, GetClientUserId(c));
    }

    RealignCaptains();

    if (g_bFightRestartPending || g_iFightRound > 0 || g_b1v1FightLive)
    {
        g_bFightRestartPending = false;
        CPrintToChatAll("%s %t", PREFIX, "Captain Replaced");
    }
    else
    {
        CPrintToChatAll("%s %t", PREFIX, "Captains Fight Setup");
    }

    if (g_hFightWait != null) { delete g_hFightWait; g_hFightWait = null; }
    g_iFightWaitTicks = 0;
    g_hFightWait = CreateTimer(0.5, Timer_DelayStart1v1, _, TIMER_FLAG_NO_MAPCHANGE);
    return Plugin_Stop;
}

void Captains_Start1v1Fight()
{
    KillFightChain();
    Captains_SetCoreReadySystem(false);
    SetCaptainStatus(CAPTAIN_STATUS_FIGHT_RESTART);
    Captains_QueueFightSpectatorCamera();
    g_iAutoSelectCountdown = -1;
    g_b1v1FightLive = false;
    g_iFightRound = 0;

    ServerCommand("mp_fadetoblack 0");
    ServerCommand("mp_freezetime 3");
    
    g_hFight1 = CreateTimer(1.0, Timer_CaptainRestart1, _, TIMER_FLAG_NO_MAPCHANGE);
    g_hFight2 = CreateTimer(2.5, Timer_CaptainRestart2, _, TIMER_FLAG_NO_MAPCHANGE);
    g_hFight3 = CreateTimer(3.5, Timer_CaptainRestart3, _, TIMER_FLAG_NO_MAPCHANGE);
    g_hFight4 = CreateTimer(4.5, Timer_CaptainFightGoLive, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_CaptainRestart1(Handle timer)
{
    g_hFight1 = null;
    ServerCommand("mp_fadetoblack 0");
    ServerCommand("mp_restartgame 1");
    ServerCommand("mp_freezetime 3");
    CPrintToChatAll("%s %t", PREFIX, "Fight On 1");
    return Plugin_Stop;
}

public Action Timer_CaptainRestart2(Handle timer)
{
    g_hFight2 = null;
    ServerCommand("mp_fadetoblack 0");
    ServerCommand("mp_restartgame 1");
    ServerCommand("mp_freezetime 3");
    CPrintToChatAll("%s %t", PREFIX, "Fight On 2");
    return Plugin_Stop;
}

public Action Timer_CaptainRestart3(Handle timer)
{
    g_hFight3 = null;
    ServerCommand("mp_freezetime 3");
    ServerCommand("mp_fadetoblack 0");
    ServerCommand("mp_restartgame 1");
    CPrintToChatAll("%s %t", PREFIX, "Fight On 3");
    return Plugin_Stop;
}

public Action Timer_CaptainFightGoLive(Handle timer)
{
    g_hFight4 = null;
    ServerCommand("mp_fadetoblack 0");
    g_b1v1FightLive = true;
    SetCaptainStatus(CAPTAIN_STATUS_FIGHT_LIVE);
    CPrintToChatAll("%s %t", PREFIX, "Battle Begin");
    return Plugin_Stop;
}

public Action Command_CPos(int client, int args)
{
    if (client == 0 || !IsClientInGame(client)) return Plugin_Handled;
    
    Menu_CPos(client);
    return Plugin_Handled;
}

void Menu_CPos(int client)
{
    Menu menu = new Menu(Handler_CPos);
    
    char buffer[128];
    Format(buffer, sizeof(buffer), "%T", "Captain Fight Positions", client);
    menu.SetTitle(buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Add CT position fight", client, g_bSetCT ? "SET" : "NOT SET");
    menu.AddItem("ct", buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Add T position fight", client, g_bSetT ? "SET" : "NOT SET");
    menu.AddItem("t", buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Save", client);
    menu.AddItem("save", buffer);
    
    menu.Display(client, MENU_TIME_FOREVER);
}

public int Handler_CPos(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char info[32];
        menu.GetItem(param2, info, sizeof(info));
        
        if (StrEqual(info, "ct"))
        {
            GetClientAbsOrigin(param1, g_fSetPosCT);
            GetClientEyeAngles(param1, g_fSetAngCT);
            g_bSetCT = true;
            CPrintToChat(param1, "%s %T", PREFIX, "CT position saved temporarily", param1);
            Menu_CPos(param1);
        }
        else if (StrEqual(info, "t"))
        {
            GetClientAbsOrigin(param1, g_fSetPosT);
            GetClientEyeAngles(param1, g_fSetAngT);
            g_bSetT = true;
            CPrintToChat(param1, "%s %T", PREFIX, "T position saved temporarily", param1);
            Menu_CPos(param1);
        }
        else if (StrEqual(info, "save"))
        {
            if (!g_bSetCT || !g_bSetT)
            {
                CPrintToChat(param1, "%s %T", PREFIX, "Must set both CT and T positions", param1);
                Menu_CPos(param1);
                return 0;
            }

            Captains_CalculateHeadAngles(g_fSetPosT, g_fSetPosCT, g_fSetAngT);
            Captains_CalculateHeadAngles(g_fSetPosCT, g_fSetPosT, g_fSetAngCT);
            
            char mapName[64];
            GetCurrentMap(mapName, sizeof(mapName));
            
            char dir[PLATFORM_MAX_PATH];
            BuildPath(Path_SM, dir, sizeof(dir), "configs/warmod_manager");
            if (!DirExists(dir))
            {
                CreateDirectory(dir, 511);
            }

            char path[PLATFORM_MAX_PATH];
            BuildPath(Path_SM, path, sizeof(path), "configs/warmod_manager/Cpositions.txt");
            
            KeyValues kv = new KeyValues("CaptainPositions");
            kv.ImportFromFile(path);
            
            kv.JumpToKey(mapName, true);
            kv.SetVector("pos_t", g_fSetPosT);
            kv.SetVector("ang_t", g_fSetAngT);
            kv.SetVector("pos_ct", g_fSetPosCT);
            kv.SetVector("ang_ct", g_fSetAngCT);
            
            kv.Rewind();
            kv.ExportToFile(path);
            delete kv;
            
            g_bSetCT = false;
            g_bSetT = false;
            
            CPrintToChat(param1, "%s %T", PREFIX, "Saved captain fight positions for map", param1, mapName);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}
