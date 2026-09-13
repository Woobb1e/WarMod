#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#undef REQUIRE_PLUGIN
#include <warmod>

#pragma newdecls required

#define PLUGIN_VERSION "1.0.0"
#define PREFIX "\x04<\x01WarMod\x04>\x01"

ConVar g_cvCaptainsMod;
ConVar g_cvCaptainsAutoSelectTime;
ConVar g_cvCaptainsWThrow;
ConVar g_cvMinReady;
ConVar g_cvActive;

int g_iCaptainT = 0;
int g_iCaptainCT = 0;
int g_iWinner = 0;
int g_iLoser = 0;
int g_iLastChoose = 0;

bool g_bCaptainsModeActive = false;
bool g_bCaptainsChosen = false;
bool g_bCaptainsPlayed = false;
int g_iAutoSelectCountdown = -1;

Menu g_hMenu = null;
bool g_bPlayerReady[MAXPLAYERS + 1];
Handle g_hReadyTimer = null;

public Plugin myinfo = {
    name        = "WarMod Manager - Captains",
    author      = "FrozDark | @kam.mouh (Ported)",
    description = "Provides captain system for WarMod",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/kam19m"
};

public void OnPluginStart()
{
    LoadTranslations("warmod_manager/captain.phrases");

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

    HookEvent("player_spawn", Event_PlayerSpawn);
    HookEvent("player_death", Event_PlayerDeath);
    HookEvent("player_team", Event_PlayerTeam, EventHookMode_Pre);
    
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
    g_bCaptainsChosen = false;
    g_bCaptainsModeActive = false;
    
    if (g_hMenu != null)
    {
        delete g_hMenu;
        g_hMenu = null;
    }
    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }
}

public void OnClientPutInServer(int client)
{
    CheckCaptainActivation();
}

void CheckCaptainActivation()
{
    if (!g_cvCaptainsMod.BoolValue)
        return;
        
    if (g_bCaptainsPlayed || g_bCaptainsModeActive)
        return;
        
    if (g_cvActive != null && !g_cvActive.BoolValue)
        return;
        
    if (!g_bCaptainsModeActive && !g_bCaptainsChosen)
    {
        int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
        if (GetClientCount(true) >= minReady)
        {
            PrintToChatAll("%s %T", PREFIX, "One per team", LANG_SERVER);
            g_bCaptainsModeActive = true;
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
    if (g_bCaptainsModeActive && !g_bCaptainsChosen)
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
        if (g_bCaptainsModeActive || g_bCaptainsChosen)
        {
            g_bCaptainsModeActive = true;
            g_bCaptainsChosen = false;
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
        }
    }
    else if (g_iCaptainCT == client)
    {
        g_iCaptainCT = 0;
        if (g_bCaptainsModeActive || g_bCaptainsChosen)
        {
            g_bCaptainsModeActive = true;
            g_bCaptainsChosen = false;
            g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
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
            if (g_iCaptainT == 0)
            {
                int target = Captains_GetRandomSpectator();
                if (target > 0)
                {
                    CS_SwitchTeam(target, 2);
                    CS_RespawnPlayer(target);
                    g_iCaptainT = target;
                }
            }
            if (g_iCaptainCT == 0)
            {
                int target = Captains_GetRandomSpectator();
                if (target > 0)
                {
                    CS_SwitchTeam(target, 3);
                    CS_RespawnPlayer(target);
                    g_iCaptainCT = target;
                }
            }
        }
        else
        {
            PrintCenterTextAll("%T", "Autoselecting", LANG_SERVER, g_iAutoSelectCountdown);
        }
    }
    return Plugin_Continue;
}

int Captains_GetRandomSpectator()
{
    int[] clients = new int[MaxClients];
    int total = 0;
    
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1)
        {
            clients[total++] = i;
        }
    }
    
    if (total > 0)
        return clients[GetRandomInt(0, total - 1)];
        
    return 0;
}

public Action Command_JoinTeam(int client, const char[] command, int args)
{
    if (!g_cvCaptainsMod.BoolValue || !g_bCaptainsModeActive || !IsClientInGame(client))
        return Plugin_Continue;
        
    char sTeam[4];
    GetCmdArg(1, sTeam, sizeof(sTeam));
    int team = StringToInt(sTeam);
    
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
            PrintToChat(client, "%s %T", PREFIX, "Captain T in team", client);
            return Plugin_Handled;
        }
    }
    else if (team == 3)
    {
        if (g_iCaptainCT != 0 && g_iCaptainCT != client)
        {
            if (GetClientTeam(client) != 1) ChangeClientTeam(client, 1);
            PrintToChat(client, "%s %T", PREFIX, "Captain CT in team", client);
            return Plugin_Handled;
        }
    }
    else if (team == 0)
    {
        if (g_iCaptainT != 0 && g_iCaptainCT != 0 && g_iCaptainT != client && g_iCaptainCT != client)
        {
            if (GetClientTeam(client) != 1) ChangeClientTeam(client, 1);
            return Plugin_Handled;
        }
    }
    
    return Plugin_Continue;
}

public Action Command_Buy(int client, const char[] command, int args)
{
    if (g_cvCaptainsMod.BoolValue && g_bCaptainsModeActive && !g_bCaptainsChosen)
    {
        return Plugin_Handled;
    }
    return Plugin_Continue;
}

public Action Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    int team = event.GetInt("team");
    
    if (!g_cvCaptainsMod.BoolValue)
        return Plugin_Continue;
        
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
        if (g_iCaptainT == 0)
        {
            g_iCaptainT = client;
            if (g_iCaptainCT != 0)
            {
                g_iAutoSelectCountdown = -1;
                ServerCommand("mp_restartgame 1");
            }
        }
    }
    else if (team == 3)
    {
        if (g_iCaptainCT == 0)
        {
            g_iCaptainCT = client;
            if (g_iCaptainT != 0)
            {
                g_iAutoSelectCountdown = -1;
                ServerCommand("mp_restartgame 1");
            }
        }
    }
    else
    {
        if (g_iCaptainT == client)
        {
            g_iCaptainT = 0;
            if (g_bCaptainsModeActive || g_bCaptainsChosen)
            {
                g_bCaptainsModeActive = true;
                g_bCaptainsChosen = false;
                g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
            }
        }
        else if (g_iCaptainCT == client)
        {
            g_iCaptainCT = 0;
            if (g_bCaptainsModeActive || g_bCaptainsChosen)
            {
                g_bCaptainsModeActive = true;
                g_bCaptainsChosen = false;
                g_iAutoSelectCountdown = g_cvCaptainsAutoSelectTime.IntValue;
            }
        }
    }
    return Plugin_Continue;
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    if (g_bCaptainsModeActive && g_iWinner == 0 && g_iLoser == 0)
    {
        if (client == g_iCaptainT || client == g_iCaptainCT)
        {
            StripAndGiveKnife(client);
        }
    }
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_bCaptainsModeActive || g_bCaptainsChosen)
        return;
        
    int client = GetClientOfUserId(event.GetInt("userid"));
    int attacker = GetClientOfUserId(event.GetInt("attacker"));
    
    if (attacker > 0 && attacker != client && g_iWinner == 0)
    {
        g_iWinner = attacker;
        g_iLoser = client;
        
        int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
        if (minReady < 3)
        {
            Captains_SendAskTeamMenu(g_iWinner);
        }
        else
        {
            DisplayPlayersToClient(g_iWinner);
        }
    }
}

void StripAndGiveKnife(int client)
{
    if (IsClientInGame(client) && IsPlayerAlive(client))
    {
        for (int i = 0; i < 5; i++)
        {
            if (i == 2) continue;
            int weapon = GetPlayerWeaponSlot(client, i);
            if (weapon != -1)
            {
                RemovePlayerItem(client, weapon);
                AcceptEntityInput(weapon, "Kill");
            }
        }
        int knife = GetPlayerWeaponSlot(client, 2);
        if (knife == -1)
        {
            knife = GivePlayerItem(client, "weapon_knife");
        }
        if (knife != -1)
        {
            EquipPlayerWeapon(client, knife);
        }
        
        SetEntProp(client, Prop_Send, "m_iAccount", 0);
    }
}

void Captains_SendAskTeamMenu(int client)
{
    Menu menu = new Menu(Handler_SelectTeam);
    char buffer[128];
    Format(buffer, sizeof(buffer), "%T", "SelectTeam", client);
    menu.SetTitle(buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Counter-Terrorists force", client);
    menu.AddItem("ct", buffer);
    Format(buffer, sizeof(buffer), "%T", "Terrorists force", client);
    menu.AddItem("t", buffer);
    
    menu.Display(client, MENU_TIME_FOREVER);
}

public int Handler_SelectTeam(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        if (g_iLoser == 0 || !IsClientInGame(g_iLoser))
        {
            PrintToChat(param1, "%s %T", PREFIX, "Competitor left the game", param1);
            return 0;
        }
        
        char info[32];
        menu.GetItem(param2, info, sizeof(info));
        
        if (StrEqual(info, "ct"))
        {
            CS_SwitchTeam(g_iWinner, 3);
            CS_SwitchTeam(g_iLoser, 2);
        }
        else
        {
            CS_SwitchTeam(g_iWinner, 2);
            CS_SwitchTeam(g_iLoser, 3);
        }
        
        g_bCaptainsModeActive = false;
        g_bCaptainsChosen = true;
        StartReadyTimer();
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

void DisplayPlayersToClient(int client)
{
    if (client == 0 || !IsClientInGame(client))
        return;
        
    g_iLastChoose = client;
    
    if (g_hMenu != null)
    {
        delete g_hMenu;
        g_hMenu = null;
    }
    
    g_hMenu = new Menu(Handler_SelectPlayer);
    g_hMenu.SetTitle("%T\n ", "SelectPlayer", client);
    g_hMenu.ExitButton = false;
    
    int count = FillMenuBySpectators(g_hMenu, client);
    
    int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
    int inGameCount = GetClientCountTeam(2) + GetClientCountTeam(3);
    
    if (count == 0 || inGameCount >= minReady)
    {
        delete g_hMenu;
        g_hMenu = null;
        
        if (inGameCount < minReady)
        {
            PrintCenterTextAll("%T", "Not enough", LANG_SERVER, minReady - inGameCount);
        }
        else
        {
            StartReadyTimer();
        }
        
        g_bCaptainsModeActive = false;
        g_bCaptainsChosen = true;
        return;
    }
    
    g_hMenu.Display(client, 4);
    CreateTimer(4.0, Timer_ReopenMenu, GetClientUserId(client));
}

int FillMenuBySpectators(Menu menu, int client)
{
    int added = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (client != i && IsClientInGame(i) && GetClientTeam(i) <= 1 && !IsFakeClient(i))
        {
            char name[64];
            char id[12];
            GetClientName(i, name, sizeof(name));
            IntToString(GetClientUserId(i), id, sizeof(id));
            menu.AddItem(id, name);
            added++;
        }
    }
    return added;
}

public Action Timer_ReopenMenu(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client == 0 || client != g_iLastChoose || g_bCaptainsChosen)
        return Plugin_Stop;
        
    DisplayPlayersToClient(client);
    return Plugin_Stop;
}

void Captains_ResumePicking()
{
    if (g_hReadyTimer != null)
    {
        KillTimer(g_hReadyTimer);
        g_hReadyTimer = null;
    }
    
    g_bCaptainsChosen = false;
    
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
            CancelClientMenu(i);
    }
    
    int winner_team = GetClientTeam(g_iWinner);
    int looser_team = GetClientTeam(g_iLoser);
    int winner_count = GetClientCountTeam(winner_team);
    int looser_count = GetClientCountTeam(looser_team);
    
    if (looser_count < winner_count)
        DisplayPlayersToClient(g_iLoser);
    else
        DisplayPlayersToClient(g_iWinner);
}

public int Handler_SelectPlayer(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char userid_str[12];
        menu.GetItem(param2, userid_str, sizeof(userid_str));
        int target = GetClientOfUserId(StringToInt(userid_str));
        
        if (target == 0 || !IsClientInGame(target))
        {
            PrintToChat(param1, "%s %T", PREFIX, "Player left the game", param1);
            DisplayPlayersToClient(param1);
            return 0;
        }
        
        int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
        int inGameCount = GetClientCountTeam(2) + GetClientCountTeam(3);
        
        if (inGameCount + 1 < minReady)
        {
            Captains_CheckTeams(param1, target);
        }
        else
        {
            int t_count = GetClientCountTeam(2);
            int ct_count = GetClientCountTeam(3);
            if (t_count > ct_count)
                CS_SwitchTeam(target, 3);
            else
                CS_SwitchTeam(target, 2);
                
            g_bCaptainsModeActive = false;
            g_bCaptainsChosen = true;
            
            StartReadyTimer();
            
            if (g_hMenu != null)
            {
                delete g_hMenu;
                g_hMenu = null;
            }
        }
    }
    else if (action == MenuAction_End)
    {
        g_hMenu = null;
        delete menu;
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
        if (looser_count < winner_count)
        {
            DisplayPlayersToClient(g_iLoser);
            return;
        }
        CS_SwitchTeam(target, winner_team);
        winner_count++;
        
        if (looser_count < winner_count)
            DisplayPlayersToClient(g_iLoser);
        else
            DisplayPlayersToClient(g_iWinner);
    }
    else
    {
        if (looser_count >= winner_count)
        {
            DisplayPlayersToClient(g_iWinner);
            return;
        }
        CS_SwitchTeam(target, looser_team);
        looser_count++;
        
        if (looser_count < winner_count)
            DisplayPlayersToClient(g_iLoser);
            
        DisplayPlayersToClient(g_iWinner);
    }
}

int GetClientCountTeam(int team)
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && GetClientTeam(i) == team)
            count++;
    }
    return count;
}

public Action Command_TeamName(int client, int args)
{
    if (client == 0 || !IsClientInGame(client))
        return Plugin_Handled;

    if (g_iCaptainT == 0 && g_iCaptainCT == 0)
    {
        PrintToChat(client, "%s Captain mode was not used or captains are not set.", PREFIX);
        return Plugin_Handled;
    }

    if (client != g_iCaptainT && client != g_iCaptainCT)
    {
        PrintToChat(client, "%s Only captains can change the team name!", PREFIX);
        return Plugin_Handled;
    }

    if (args < 1)
    {
        PrintToChat(client, "%s Usage: !c <Team Name>", PREFIX);
        return Plugin_Handled;
    }

    char name[64];
    GetCmdArgString(name, sizeof(name));
    StripQuotes(name);

    int team = GetClientTeam(client);
    if (team == 2)
    {
        ConVar cvTName = FindConVar("wm_t");
        if (cvTName != null) cvTName.SetString(name);
        else ServerCommand("wm_t \"%s\"", name);
        PrintToChatAll("%s Terrorist team name set to: \x03%s", PREFIX, name);
    }
    else if (team == 3)
    {
        ConVar cvCTName = FindConVar("wm_ct");
        if (cvCTName != null) cvCTName.SetString(name);
        else ServerCommand("wm_ct \"%s\"", name);
        PrintToChatAll("%s Counter-Terrorist team name set to: \x03%s", PREFIX, name);
    }
    else
    {
        PrintToChat(client, "%s You must be on a team to change its name.", PREFIX);
    }

    return Plugin_Handled;
}

void SendReadyMenu(int client)
{
    if (client == 0 || !IsClientInGame(client) || g_bPlayerReady[client]) return;
    Menu menu = new Menu(Handler_ReadyMenu);
    
    char buffer[128];
    Format(buffer, sizeof(buffer), "%T", "ReadyMenu_Title", client);
    menu.SetTitle(buffer);
    
    Format(buffer, sizeof(buffer), "%T", "ReadyMenu_Accept", client);
    menu.AddItem("yes", buffer);
    
    Format(buffer, sizeof(buffer), "%T", "ReadyMenu_Decline", client);
    menu.AddItem("no", buffer);
    
    menu.Display(client, 9);
}

public int Handler_ReadyMenu(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char info[32];
        menu.GetItem(param2, info, sizeof(info));
        if (StrEqual(info, "yes"))
        {
            g_bPlayerReady[param1] = true;
            FakeClientCommand(param1, "say /r");
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

public int OnResetMatch()
{
    Captains_ResetState();
    return 0;
}

public int OnEndMatch()
{
    Captains_ResetState();
    return 0;
}

public int Warmod_OnWarmup()
{
    Captains_ResetState();
    return 0;
}

public int Warmod_OnMatchCancelled()
{
    Captains_ResetState();
    return 0;
}

public Action Timer_CheckActivation(Handle timer)
{
    CheckCaptainActivation();
    return Plugin_Stop;
}

void StartReadyTimer()
{
    for (int i = 1; i <= MaxClients; i++)
        g_bPlayerReady[i] = false;
        
    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }
    
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
            SendReadyMenu(i);
    }
    
    g_hReadyTimer = CreateTimer(10.0, Timer_ReopenReadyMenu, _, TIMER_REPEAT);
}

public Action Timer_ReopenReadyMenu(Handle timer)
{
    if (!g_bCaptainsChosen)
    {
        g_hReadyTimer = null;
        return Plugin_Stop;
    }
    
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1 && !g_bPlayerReady[i])
        {
            SendReadyMenu(i);
        }
    }
    return Plugin_Continue;
}

public Action Command_Say(int client, const char[] command, int args)
{
    if (!g_bCaptainsChosen || client == 0 || !IsClientInGame(client))
        return Plugin_Continue;
        
    char text[32];
    GetCmdArgString(text, sizeof(text));
    StripQuotes(text);
    
    if (StrEqual(text, "/r", false) || StrEqual(text, ".ready", false) || StrEqual(text, "!ready", false))
    {
        g_bPlayerReady[client] = true;
    }
    else if (StrEqual(text, "/ur", false) || StrEqual(text, ".unready", false) || StrEqual(text, "!unready", false))
    {
        g_bPlayerReady[client] = false;
    }
    return Plugin_Continue;
}

public int OnLiveOn3()
{
    Captains_OnMatchStart();
    return 0;
}
public int Warmod_OnLiveStarting()
{
    Captains_OnMatchStart();
    return 0;
}

void Captains_OnMatchStart()
{
    g_bCaptainsPlayed = true;
    g_bCaptainsModeActive = false;
    g_bCaptainsChosen = false;
    if (g_hReadyTimer != null)
    {
        delete g_hReadyTimer;
        g_hReadyTimer = null;
    }
}
