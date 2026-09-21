#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>
#undef REQUIRE_PLUGIN
#include <warmod>

#pragma newdecls required

#define PLUGIN_VERSION "2.6.1"
#define PREFIX "{lightgreen}[{default}LN{lightgreen}]"

#define CAPTAIN_CLASS_WAIT_TICKS 20

/*class selection screen */

#define CAPTAIN_JOINSTATE_PICKING_CLASS 2

ConVar g_cvCaptainsMod;
ConVar g_cvCaptainsAutoSelectTime;
ConVar g_cvCaptainsWThrow;
ConVar g_cvMinReady;
ConVar g_cvActive;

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
bool g_bKnifeRoundInProgress = false; 
bool g_b1v1FightLive = false;
bool g_bReadyPhaseActive = false;
int g_iAutoSelectCountdown = -1;
int g_iFightRound = 0;

bool g_bPlayerReady[MAXPLAYERS + 1];
int g_iReadyRepromptTicks[MAXPLAYERS + 1];
Handle g_hReadyTimer = null;

Handle g_hFight1 = null;
Handle g_hFight2 = null;
Handle g_hFight3 = null;
Handle g_hFight4 = null;
Handle g_hFightTakeover = null;

Handle g_hFightWait = null;
int g_iFightWaitTicks = 0;


Handle g_hReadyGuard = null;
Handle g_hReadyHandover = null;
int g_iReadyHandoverRetries = 0;

public Plugin myinfo = {

    name        = "WarMod Manager - Captains",
    author      = "@kam.mouh x Woobbie",
    description = "Provides captain system with instant arena teleport and freezetime for WarMod",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/kam19m"

};

public void OnPluginStart()
{
    LoadTranslations("warmod_manager/captains");

    g_cvCaptainsMod = CreateConVar("wm_captains_enable", "1", "Integrate captains mode to easy start the mix", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvCaptainsAutoSelectTime = CreateConVar("wm_captains_auto_select_time", "30", "How long to wait for captains before auto select them", FCVAR_NONE, true, 0.0, true, 60.0);
    g_cvCaptainsWThrow = CreateConVar("wm_captains_watermelon_throw", "0", "Enable captains watermelon throwing", FCVAR_NONE, true, 0.0, true, 1.0);
    
    AddCommandListener(Command_JoinTeam, "jointeam");
    AddCommandListener(Command_Say, "say");
    AddCommandListener(Command_Say, "say_team");
    AddCommandListener(Command_Buy, "buy");
    AddCommandListener(Command_Buy, "autobuy");
    AddCommandListener(Command_Buy, "rebuy");
    RegConsoleCmd("sm_c", Command_TeamName, "Change team name (Captains only)");
    RegConsoleCmd("sm_clan", Command_TeamName, "Change team name (Captains only)");

    HookEvent("player_spawn", Event_PlayerSpawn);
    HookEvent("player_death", Event_PlayerDeath);
    HookEvent("player_team", Event_PlayerTeam, EventHookMode_Pre);
    HookEvent("round_start", Event_RoundStart, EventHookMode_PostNoCopy);
    HookEvent("round_end", Event_RoundEnd);
    
    AddCommandListener(Command_JoinClass, "joinclass");
    
    CreateTimer(1.0, Timer_EverySecond, _, TIMER_REPEAT);
}

public void OnAllPluginsLoaded()
{
    g_cvActive = FindConVar("wm_active");
    g_cvMinReady = FindConVar("wm_min_ready");
    
    if (g_cvActive != null)
        g_cvActive.AddChangeHook(OnConVarChanged);
    if (g_cvMinReady != null)
        g_cvMinReady.AddChangeHook(OnConVarChanged);
        
    g_cvCaptainsMod.AddChangeHook(OnConVarChanged);
}

public void OnConVarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
    if (convar == g_cvCaptainsMod && !g_cvCaptainsMod.BoolValue)
    {
        Captains_ResetState();
        g_bCaptainsPlayed = false;
    }
    CheckCaptainActivation();
}

public void OnMapStart()
{
    g_bCaptainsPlayed = false;
    Captains_ResetState();
}

public void OnMapEnd()
{
    g_bCaptainsPlayed = false;
    Captains_ResetState();
}

void Captains_ResetState()
{
    g_iCaptainT = 0;
    g_iCaptainCT = 0;
    g_iWinner = 0;
    g_iLoser = 0;
    g_iAutoSelectCountdown = -1;
    g_iLastChoose = 0;
    g_iFightRound = 0;
    g_bReadyPhaseActive = false;
    g_bCaptainsChosen = false;
    g_bCaptainsModeActive = false;
    g_bCaptainsPlayed = false;
    g_bKnifeRoundInProgress = false;
    g_b1v1FightLive = false;
    
    for (int i = 1; i <= MaxClients; i++)
    {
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

    KillFightChain();

    if (g_hReadyGuard != null) { delete g_hReadyGuard; g_hReadyGuard = null; }
    if (g_hReadyHandover != null) { delete g_hReadyHandover; g_hReadyHandover = null; }
    g_iReadyHandoverRetries = 0;
}

public void OnClientPutInServer(int client)
{
    CheckCaptainActivation();
}

void CheckCaptainActivation()
{
    if (!g_cvCaptainsMod.BoolValue) return;
    if (g_bCaptainsPlayed || g_bCaptainsModeActive) return;
    if (g_cvActive != null && !g_cvActive.BoolValue) return;
        
    if (!g_bCaptainsModeActive && !g_bCaptainsChosen)
    {
        int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
        if (GetRealClientCount() >= minReady)
        {
            CPrintToChatAll("%s %t", PREFIX, "One per team");
            g_bCaptainsModeActive = true;
            Captains_ForceCoreReadyOff();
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
    
    if ((g_bCaptainsModeActive && !g_bCaptainsChosen) || (g_bCaptainsChosen && !g_bCaptainsPlayed && g_iWinner != 0 && g_iLoser != 0))
    {
        if (g_iWinner == client || g_iLoser == client)
        {
            Captains_ResetState();
            OnClientPutInServer(0);
            return;
        }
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
                else
                {
                    bSuccessT = false;
                }
            }
            if (g_iCaptainCT == 0)
            {
                int target = Captains_GetRandomSpectator();
                if (target > 0 && target != g_iCaptainT)
                {
                    g_iCaptainCT = target;
                    if (GetClientTeam(target) != 3) CS_SwitchTeam(target, 3);
                }
                else
                {
                    bSuccessCT = false;
                }
            }
            
            if (!bSuccessT || !bSuccessCT || g_iCaptainT == g_iCaptainCT)
            {
                g_iAutoSelectCountdown = 5;
            }
            else
            {
                Captains_PrepareFightAfterAutoSelect();
            }
        }
        else
        {
            PrintCenterTextAll("%t", "Autoselecting", g_iAutoSelectCountdown);
        }
    }
    return Plugin_Continue;
}

public Action Timer_DelayStart1v1(Handle timer)
{
    g_hFightWait = null;

    if (g_iCaptainT == 0 || g_iCaptainCT == 0 || g_iCaptainT == g_iCaptainCT)
        return Plugin_Stop;

    if (!IsPlayerAlive(g_iCaptainT) || !IsPlayerAlive(g_iCaptainCT))
    {
        g_iFightWaitTicks++;

        if (g_iFightWaitTicks >= CAPTAIN_CLASS_WAIT_TICKS)
        {
            g_iFightWaitTicks = 0;

            Captains_ReleaseUnpickedCaptain(g_iCaptainT);
            Captains_ReleaseUnpickedCaptain(g_iCaptainCT);

            return Plugin_Stop;
        }

        PrintCenterTextAll("%t", "Captains Choosing Class");
        g_hFightWait = CreateTimer(0.5, Timer_DelayStart1v1, _, TIMER_FLAG_NO_MAPCHANGE);
        return Plugin_Stop;
    }

    g_iFightWaitTicks = 0;
    Captains_Start1v1Fight();
    return Plugin_Stop;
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
    
    if (total > 0)
        return clients[GetRandomInt(0, total - 1)];
    return 0;
}

public Action Command_JoinTeam(int client, const char[] command, int args)
{
    if (!g_cvCaptainsMod.BoolValue || !IsClientInGame(client))
        return Plugin_Continue;
        
    if (!g_bCaptainsModeActive && !(g_bCaptainsChosen && !g_bCaptainsPlayed))
        return Plugin_Continue;
        
    if ((g_iWinner != 0 || g_iLoser != 0) && (client == g_iCaptainT || client == g_iCaptainCT))
    {
        CPrintToChat(client, "%s %T", PREFIX, "Cannot change team", client);
        return Plugin_Handled;
    }
        
    char sTeam[16];
    GetCmdArg(1, sTeam, sizeof(sTeam));
    int team = StringToInt(sTeam);

    if (StrEqual(sTeam, "auto", false) || StrEqual(sTeam, "0") || StrEqual(sTeam, "5") || team == 0 || team == 5)
    {
        return Plugin_Handled;
    }

    if (g_bCaptainsChosen && !g_bCaptainsPlayed)
    {
        if (team != 1)
        {
            CPrintToChat(client, "%s %T", PREFIX, "Wait For Draft", client);
            return Plugin_Handled;
        }
        return Plugin_Continue;
    }
    
    if (client == g_iCaptainT && team == 3)
    {
        CPrintToChat(client, "%s %T", PREFIX, "Captain T Switch Spec", client);
        return Plugin_Handled;
    }
    if (client == g_iCaptainCT && team == 2)
    {
        CPrintToChat(client, "%s %T", PREFIX, "Captain CT Switch Spec", client);
        return Plugin_Handled;
    }
    
    if (team == 1)
    {
        if (g_iAutoSelectCountdown != -1 && (g_iCaptainT == client || g_iCaptainCT == client))
            return Plugin_Handled;
        return Plugin_Continue;
    }
    
    if (team == 2)
    {
        if (g_iCaptainT != 0 && g_iCaptainT != client)
        {
            if (GetClientTeam(client) != 1) ChangeClientTeam(client, 1);
            CPrintToChat(client, "%s %T", PREFIX, "Captain T in team", client);
            return Plugin_Handled;
        }
    }
    else if (team == 3)
    {
        if (g_iCaptainCT != 0 && g_iCaptainCT != client)
        {
            if (GetClientTeam(client) != 1) ChangeClientTeam(client, 1);
            CPrintToChat(client, "%s %T", PREFIX, "Captain CT in team", client);
            return Plugin_Handled;
        }
    }
    
    return Plugin_Continue;
}

public Action Command_JoinClass(int client, const char[] command, int args)
{
    if (client > 0 && IsClientInGame(client) && !IsPlayerAlive(client) && GetClientTeam(client) > 1)
    {
        CreateTimer(0.2, Timer_RespawnOnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
    }
    return Plugin_Continue;
}

public Action Timer_RespawnOnClassChosen(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client) && !IsPlayerAlive(client) && GetClientTeam(client) > 1)
    {
        CS_RespawnPlayer(client);
    }
    return Plugin_Stop;
}

public Action Command_Buy(int client, const char[] command, int args)
{
    if (g_cvCaptainsMod.BoolValue && g_bCaptainsModeActive && !g_bCaptainsChosen) return Plugin_Handled;
    return Plugin_Continue;
}

public Action Command_Say(int client, const char[] command, int args)
{
    if (client == 0 || !IsClientInGame(client))
        return Plugin_Continue;
        
    char text[32];
    GetCmdArgString(text, sizeof(text));
    StripQuotes(text);
    
    if (g_bReadyPhaseActive)
    {
        if (StrEqual(text, "/r", false) || StrEqual(text, ".ready", false) || StrEqual(text, "!ready", false) ||
            StrEqual(text, ".rdy", false) || StrEqual(text, "!rdy", false) || StrEqual(text, "/rdy", false))
        {
            g_bPlayerReady[client] = true;
            CheckAndLaunchKnifeRound();
            return Plugin_Handled;
        }
        else if (StrEqual(text, "/ur", false) || StrEqual(text, ".unready", false) || StrEqual(text, "!unready", false))
        {
            g_bPlayerReady[client] = false;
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

    if (oldteam == 2 && g_iCaptainT == client && team != 2) g_iCaptainT = 0;
    if (oldteam == 3 && g_iCaptainCT == client && team != 3) g_iCaptainCT = 0;
        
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
            if (g_iCaptainCT != 0 && g_iCaptainCT != client) Captains_ScheduleTakeover();
        }
    }
    else if (team == 3)
    {
        if (g_iCaptainCT == 0 && g_iCaptainT != client)
        {
            g_iCaptainCT = client;
            if (g_iCaptainT != 0 && g_iCaptainT != client) Captains_ScheduleTakeover();
        }
    }
    else
    {

        if ((oldteam == 2 || oldteam == 3) && g_iWinner == 0 && g_iLoser == 0
            && (g_iCaptainT == 0 || g_iCaptainCT == 0) && g_iAutoSelectCountdown == -1)
        {
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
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
        }
        if (g_iCaptainCT == client && g_bCaptainsModeActive)
        {
            g_iCaptainCT = 0;
            g_bCaptainsChosen = false;
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
        }
    }
    return Plugin_Continue;
}

/* =========================================================================
 *  INSTANT FRAME-0 TELEPORT ON PLAYER SPAWN (NO RESPAWN AREA VISIBLE)
 * ========================================================================= */
 
public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (client <= 0 || !IsClientInGame(client)) return;

    if (g_bCaptainsModeActive && g_iWinner == 0 && g_iLoser == 0)
    {

        if (client != g_iCaptainT && client != g_iCaptainCT) return;

        StripAndGiveKnife(client);
        CreateTimer(0.1, Timer_ForceMoneyZero, GetClientUserId(client));

        RealignCaptains();
    }
}

void RealignCaptains()
{
    TeleportSingleCaptain(g_iCaptainT);
    TeleportSingleCaptain(g_iCaptainCT);
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_bCaptainsModeActive || g_iWinner != 0 || g_iLoser != 0) return;

    g_iFightRound++;

    RealignCaptains();
}

bool Captains_ShouldSwapSides()
{
    return (g_iFightRound > 0 && (g_iFightRound % 2) == 1);
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_bCaptainsModeActive || g_bCaptainsChosen)
        return;
        
    int client = GetClientOfUserId(event.GetInt("userid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));
    
    if (attacker > 0 && attacker != client && g_iWinner == 0 && g_iCaptainT != g_iCaptainCT)
    {
        g_iWinner = attacker;
        g_iLoser = client;
        
        DisplayPlayersToClient(g_iWinner);
    }
}

void StripAndGiveKnife(int client)
{
    if (client <= 0 || !IsClientInGame(client) || !IsPlayerAlive(client)) return;

    for (int i = 0; i < 5; i++)
    {
        if (i == 2) continue;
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
    return Plugin_Handled;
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
        }
        else Captains_StartMatchPhase();
        return;
    }

    Panel panel = new Panel();
    Format(buffer, sizeof(buffer), "%T\n ", "SelectPlayer", client);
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
        if (i != g_iLastChoose && IsClientInGame(i) && GetClientTeam(i) <= 1 && !IsFakeClient(i))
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
    if (g_hReadyTimer != null) { KillTimer(g_hReadyTimer); g_hReadyTimer = null; }
    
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
        DisplayPlayersToClient(g_iWinner);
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

    int team = GetClientTeam(client);
    if (team == 2)
    {
        ServerCommand("t \"%s\"", name);
        CPrintToChatAll("%s %t", PREFIX, "Team Name Set T", name);
    }
    else if (team == 3)
    {
        ServerCommand("ct \"%s\"", name);
        CPrintToChatAll("%s %t", PREFIX, "Team Name Set CT", name);
    }
    return Plugin_Handled;
}

public int OnResetMatch() { Captains_ResetState(); return 0; }
public int OnEndMatch() { Captains_ResetState(); return 0; }
public int Warmod_OnWarmup() { Captains_ResetState(); return 0; }
public int Warmod_OnMatchCancelled() { Captains_ResetState(); return 0; }
public int OnLiveOn3() { Captains_OnMatchStart(); return 0; }
public int Warmod_OnLiveStarting() { Captains_OnMatchStart(); return 0; }

void Captains_OnMatchStart()
{
    g_bCaptainsPlayed = true;
    g_bCaptainsModeActive = false;
    g_bCaptainsChosen = false;
    g_bKnifeRoundInProgress = false;
    g_bReadyPhaseActive = false;
    if (g_hReadyGuard != null) { delete g_hReadyGuard; g_hReadyGuard = null; }
    if (g_hReadyHandover != null) { delete g_hReadyHandover; g_hReadyHandover = null; }
    g_iReadyHandoverRetries = 0;
    if (g_hReadyTimer != null) { delete g_hReadyTimer; g_hReadyTimer = null; }
}

void Captains_StartMatchPhase()
{
    g_bCaptainsModeActive = false;
    g_bCaptainsChosen = true;

    CreateTimer(1.0, Timer_StartReadyPhaseDelay, _, TIMER_FLAG_NO_MAPCHANGE);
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

    for (int i = 1; i <= MaxClients; i++)
    {
        g_bPlayerReady[i] = false;
        g_iReadyRepromptTicks[i] = 0;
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

/* =========================================================================
 *  CORE READY SYSTEM OWNERSHIP
 * ========================================================================= */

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

bool Captains_IsCaptainsPhaseRunning()
{
    return (g_bCaptainsModeActive || (g_bCaptainsChosen && !g_bCaptainsPlayed));
}

void Captains_ForceCoreReadyOff()
{
    if (!Captains_SetCoreReadySystem(false)) return;

    if (g_hReadyGuard != null) return;
    g_hReadyGuard = CreateTimer(5.0, Timer_CoreReadyGuard, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_CoreReadyGuard(Handle timer)
{
    if (g_bReadyPhaseActive || g_bCaptainsPlayed || !Captains_IsCaptainsPhaseRunning())
    {
        g_hReadyGuard = null;
        return Plugin_Stop;
    }

    if (Captains_IsCoreReadySystemOn()) Captains_SetCoreReadySystem(false);
    return Plugin_Continue;
}

void Captains_HandoverToCoreReady()
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_SetReadySystem") != FeatureStatus_Available) return;

    Captains_SetCoreReadySystem(true);

    if (Captains_IsCoreReadySystemOn())
    {
        CPrintToChatAll("%s %t", PREFIX, "Ready Phase Handover");
        return;
    }

    g_iReadyHandoverRetries = 10;
    if (g_hReadyHandover != null) { delete g_hReadyHandover; g_hReadyHandover = null; }
    g_hReadyHandover = CreateTimer(1.0, Timer_ReadyHandoverRetry, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_ReadyHandoverRetry(Handle timer)
{
    g_hReadyHandover = null;

    if (!g_bReadyPhaseActive || g_iReadyHandoverRetries <= 0) return Plugin_Stop;

    g_iReadyHandoverRetries--;
    Captains_SetCoreReadySystem(true);

    if (Captains_IsCoreReadySystemOn())
    {
        CPrintToChatAll("%s %t", PREFIX, "Ready Phase Handover");
        return Plugin_Stop;
    }

    g_hReadyHandover = CreateTimer(1.0, Timer_ReadyHandoverRetry, _, TIMER_FLAG_NO_MAPCHANGE);
    return Plugin_Stop;
}

void SyncCoreReadyPanel(int client, bool ready)
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_SetPlayerReady") == FeatureStatus_Available)
    {
        Warmod_SetPlayerReady(client, ready);
    }
}

void ShowCaptainReadyMenu(int client)
{
    if (client <= 0 || !IsClientInGame(client)) return;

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
    if (action == MenuAction_Select && g_bReadyPhaseActive)
    {
        g_iReadyRepromptTicks[param1] = 0;

        if (param2 == 1)
        {
            if (!g_bPlayerReady[param1])
            {
                g_bPlayerReady[param1] = true;
                SyncCoreReadyPanel(param1, true);
            }
            CheckAndLaunchKnifeRound();
        }
        else if (param2 == 2)
        {
            if (g_bPlayerReady[param1])
            {
                g_bPlayerReady[param1] = false;
                SyncCoreReadyPanel(param1, false);
            }

            g_iReadyRepromptTicks[param1] = 1;
        }
    }
    else if (action == MenuAction_Cancel && g_bReadyPhaseActive)
    {

        if (!g_bPlayerReady[param1] && (param1 == g_iCaptainT || param1 == g_iCaptainCT))
        {
            g_iReadyRepromptTicks[param1] = 1;
        }
    }
    return 0;
}

public Action Timer_ReadyCountdownCheck(Handle timer)
{
    if (g_iReadyCountdown > 0)
    {
        g_iReadyCountdown--;
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_iReadyRepromptTicks[i] <= 0) continue;

        if (!IsClientInGame(i) || IsFakeClient(i) || GetClientTeam(i) <= 1 || g_bPlayerReady[i])
        {
            g_iReadyRepromptTicks[i] = 0;
            continue;
        }

        g_iReadyRepromptTicks[i]++;
        if (g_iReadyRepromptTicks[i] >= 10)
        {
            g_iReadyRepromptTicks[i] = 0;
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

    return (required > 0 && ready >= required);
}

void CheckAndLaunchKnifeRound()
{
    if (CheckAllPlayersReady())
    {
        StartKnifeRoundDirectly();
    }
}

void StartKnifeRoundDirectly()
{
    g_bReadyPhaseActive = false;

    Captains_SetCoreReadySystem(false);
    if (g_hReadyHandover != null) { delete g_hReadyHandover; g_hReadyHandover = null; }
    g_iReadyHandoverRetries = 0;

    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i)) CancelClientMenu(i);
    }

    g_bKnifeRoundInProgress = true;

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
            CreateTimer(5.0, Timer_DelayKnifeVote, winner);
        }
    }
}

public Action Timer_DelayKnifeVote(Handle timer, any winner)
{
    int captain = 0;
    
    if (winner == 2 && g_iCaptainT != 0 && IsClientInGame(g_iCaptainT)) captain = g_iCaptainT;
    else if (winner == 3 && g_iCaptainCT != 0 && IsClientInGame(g_iCaptainCT)) captain = g_iCaptainCT;
    
    if (captain == 0)
    {
        for (int i = 1; i <= MaxClients; i++)
            if (IsClientInGame(i) && GetClientTeam(i) == winner && !IsFakeClient(i)) { captain = i; break; }
    }
    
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
            
            for (int i = 1; i <= MaxClients; i++)
            {
                if (IsClientInGame(i) && GetClientTeam(i) > 1)
                {
                    int otherTeam = (GetClientTeam(i) == 2) ? 3 : 2;
                    CS_SwitchTeam(i, otherTeam);
                }
            }
            
            int temp = g_iCaptainT;
            g_iCaptainT = g_iCaptainCT;
            g_iCaptainCT = temp;
        }
        else
        {
            CPrintToChatAll("%s %t", PREFIX, "Knife Vote Stay Chosen");
        }
        
        CreateTimer(2.0, Timer_ForceLive);
    }
    else if (action == MenuAction_Cancel)
    {
        if (param2 == MenuCancel_Interrupted)
        {
            CreateTimer(0.5, Timer_ReopenVoteMenu, param1);
        }
        else
        {
            CPrintToChatAll("%s %t", PREFIX, "Knife Vote Stay Chosen");
            CreateTimer(1.0, Timer_ForceLive);
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

public Action Timer_ReopenVoteMenu(Handle timer, any client)
{
    if (IsClientInGame(client))
    {
        ShowVoteMenu(client);
    }
    return Plugin_Stop;
}

public Action Timer_ForceLive(Handle timer)
{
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

    CS_RespawnPlayer(client);
}

/* Captains_OpenClassMenuIfDead */

void Captains_OpenClassMenuIfDead(int client)
{
    if (client <= 0 || !IsClientInGame(client)) return;
    if (GetClientTeam(client) <= 1) return;
    if (IsPlayerAlive(client)) return;

    /* Reset the class state so the engine accepts a new selection */

    if (HasEntProp(client, Prop_Send, "m_iClass"))
        SetEntProp(client, Prop_Send, "m_iClass", 0);
    if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
        SetEntProp(client, Prop_Send, "m_iJoiningState", CAPTAIN_JOINSTATE_PICKING_CLASS);

    /* Class */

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

    /* Close the class */

    KeyValues kv = new KeyValues("data");
    ShowVGUIPanel(client, "class_ter", kv, false);
    ShowVGUIPanel(client, "class_ct",  kv, false);
    ShowVGUIPanel(client, "team",      kv, false);
    delete kv;

    /* Back to spectators */

    ChangeClientTeam(client, 1);

    /* Free the captain slot ... */

    if (g_iCaptainT == client)  g_iCaptainT = 0;
    if (g_iCaptainCT == client) g_iCaptainCT = 0;
    g_bCaptainsChosen = false;

    if (g_iAutoSelectCountdown <= 0)
    {
        g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
    }

    CPrintToChatAll("%s %t", PREFIX, "Captain Left Fight");
}

/* Captains_PrepareFightAfterAutoSelect */

void Captains_PrepareFightAfterAutoSelect()
{
    CPrintToChatAll("%s %t", PREFIX, "Captains Choosing Class");
    Captains_BeginFightSetup();
}

/* Captains_BeginFightSetup */

void Captains_BeginFightSetup()
{
    Captains_OpenClassMenuIfDead(g_iCaptainT);
    Captains_OpenClassMenuIfDead(g_iCaptainCT);

    if (g_hFightWait != null) { delete g_hFightWait; g_hFightWait = null; }
    g_iFightWaitTicks = 0;
    g_hFightWait = CreateTimer(0.5, Timer_DelayStart1v1, _, TIMER_FLAG_NO_MAPCHANGE);
}

// ------------------------------------------------------------
// EXCLUSIVE COORDINATES TP SYSTEM (STATIC POSITIONS)
// ------------------------------------------------------------

bool GetMapArenaPositions(char[] mapName, float posT[3], float angT[3], float posCT[3], float angCT[3])
{
    if (StrEqual(mapName, "de_dust2", false))
    {
        posT[0] = -1659.69; posT[1] = 102.22; posT[2] = 4.15;
        angT[0] = 358.17;   angT[1] = 89.80;  angT[2] = 0.00;

        posCT[0] = -1658.68; posCT[1] = 402.88; posCT[2] = 4.33;
        angCT[0] = 358.12;   angCT[1] = 267.84; angCT[2] = 0.00;
        return true;
    }
    return false;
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

        if (Captains_ShouldSwapSides())
        {
            if (bSeatT) TeleportEntity(client, posCT, angCT, vZero);
            else        TeleportEntity(client, posT, angT, vZero);
        }
        else
        {
            if (bSeatT) TeleportEntity(client, posT, angT, vZero);
            else        TeleportEntity(client, posCT, angCT, vZero);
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
    CPrintToChatAll("%s %t", PREFIX, "Captain Replaced");

    Captains_BeginFightSetup();
    return Plugin_Stop;
}

/* =========================================================================
 *  3-RESTART COUNTDOWN FOR 1v1 CAPTAIN FIGHT (WARMOD LO3 TIMING)
 * ========================================================================= */

void Captains_Start1v1Fight()
{
    KillFightChain();
    Captains_ForceCoreReadyOff();
    g_iAutoSelectCountdown = -1;
    g_b1v1FightLive = false;
    g_iFightRound = 0;
    
    ServerCommand("mp_freezetime 0");
    
    g_hFight1 = CreateTimer(1.0, Timer_CaptainRestart1, _, TIMER_FLAG_NO_MAPCHANGE);
    g_hFight2 = CreateTimer(2.5, Timer_CaptainRestart2, _, TIMER_FLAG_NO_MAPCHANGE);
    g_hFight3 = CreateTimer(3.5, Timer_CaptainRestart3, _, TIMER_FLAG_NO_MAPCHANGE);
    g_hFight4 = CreateTimer(4.5, Timer_CaptainFightGoLive, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_CaptainRestart1(Handle timer)
{
    g_hFight1 = null;
    ServerCommand("mp_restartgame 1");
    ServerCommand("mp_freezetime 0");
    CPrintToChatAll("%s %t", PREFIX, "Fight On 1");
    return Plugin_Stop;
}

public Action Timer_CaptainRestart2(Handle timer)
{
    g_hFight2 = null;
    ServerCommand("mp_restartgame 1");
    ServerCommand("mp_freezetime 0");
    CPrintToChatAll("%s %t", PREFIX, "Fight On 2");
    return Plugin_Stop;
}

public Action Timer_CaptainRestart3(Handle timer)
{
    g_hFight3 = null;
    ServerCommand("mp_freezetime 5");
    ServerCommand("mp_restartgame 1");
    CPrintToChatAll("%s %t", PREFIX, "Fight On 3");
    return Plugin_Stop;
}

public Action Timer_CaptainFightGoLive(Handle timer)
{
    g_hFight4 = null;
    g_b1v1FightLive = true;
    CPrintToChatAll("%s %t", PREFIX, "Battle Begin");
    return Plugin_Stop;
}
