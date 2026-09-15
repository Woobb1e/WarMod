#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>
#undef REQUIRE_PLUGIN
#include <warmod>

#pragma newdecls required

#define PLUGIN_VERSION "1.5"
#define PREFIX "{green}<{default}WarMod{green}>{white}"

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
bool g_bTeamKnifeRoundStarted = false;
bool g_b1v1FightLive = false;
int g_iAutoSelectCountdown = -1;


bool g_bPlayerReady[MAXPLAYERS + 1];
Handle g_hReadyTimer = null;

public Plugin myinfo = {
    name        = "WarMod Manager - Captains",
    author      = "@kam.mouh (Rewritten, Upgrade)",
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
    g_bCaptainsChosen = false;
    g_bCaptainsModeActive = false;
    g_bCaptainsPlayed = false;
    g_bTeamKnifeRoundStarted = false;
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
        if (GetRealClientCount() >= minReady)
        {
            CPrintToChatAll("%s %t", PREFIX, "One per team");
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
    g_bPlayerReady[client] = false;
    
    if ((g_bCaptainsModeActive && !g_bCaptainsChosen) || (g_bCaptainsChosen && !g_bCaptainsPlayed && !g_bTeamKnifeRoundStarted && g_iWinner != 0 && g_iLoser != 0))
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
                    ForcePlayerTeamAndSpawn(target, 2);
                    g_iCaptainT = target;
                }
                else
                {
                    bSuccessT = false;
                }
            }
            if (g_iCaptainCT == 0)
            {
                int target = Captains_GetRandomSpectator();
                if (target > 0)
                {
                    ForcePlayerTeamAndSpawn(target, 3);
                    g_iCaptainCT = target;
                }
                else
                {
                    bSuccessCT = false;
                }
            }
            
            if (!bSuccessT || !bSuccessCT)
            {
                g_iAutoSelectCountdown = 5;
            }
        }
        else
        {
            PrintCenterTextAll("%t", "Autoselecting", g_iAutoSelectCountdown);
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
    if (!g_cvCaptainsMod.BoolValue || !IsClientInGame(client))
        return Plugin_Continue;
        
    if (!g_bCaptainsModeActive && !(g_bCaptainsChosen && !g_bCaptainsPlayed))
        return Plugin_Continue;
        
    if ((g_iWinner != 0 || g_iLoser != 0) && (client == g_iCaptainT || client == g_iCaptainCT))
    {
        CPrintToChat(client, "%s %T", PREFIX, "Cannot change team", client);
        return Plugin_Handled;
    }
        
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

public Action Command_JoinClass(int client, const char[] command, int args)
{
    if (g_cvCaptainsMod.BoolValue && g_bCaptainsModeActive)
    {
        ShowVGUIPanel(client, "class_ter", INVALID_HANDLE, false);
        ShowVGUIPanel(client, "class_ct", INVALID_HANDLE, false);
        return Plugin_Handled;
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

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
    if (g_bCaptainsChosen && !g_bCaptainsPlayed)
    {
        g_bTeamKnifeRoundStarted = true;
    }
}

public Action Timer_ForceKnife(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client) && IsPlayerAlive(client))
    {
        FakeClientCommand(client, "use weapon_knife");
    }
    return Plugin_Stop;
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
    if (g_bCaptainsChosen && !g_bCaptainsPlayed && g_bTeamKnifeRoundStarted)
    {
        ConVar cvAutoKnife = FindConVar("wm_auto_knife");
        if (cvAutoKnife != null && cvAutoKnife.BoolValue == false)
            return;
            
        CSRoundEndReason reason = view_as<CSRoundEndReason>(event.GetInt("reason"));
        
        if (reason == CSRoundEnd_CTWin || reason == CSRoundEnd_TerroristWin)
        {
            int winner = event.GetInt("winner");
            if (winner == 2 || winner == 3)
            {
                CreateTimer(1.0, Timer_DelayKnifeVote, winner);
            }
        }
    }
}

public Action Timer_DelayKnifeVote(Handle timer, any winner)
{
    TriggerKnifeVote(winner);
    return Plugin_Stop;
}

public Action Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    int client = GetClientOfUserId(event.GetInt("userid"));
    int team = event.GetInt("team");
    
    if (!g_cvCaptainsMod.BoolValue)
        return Plugin_Continue;
        
    if (!g_bCaptainsModeActive)
    {
        if (g_bCaptainsChosen && !g_bCaptainsPlayed && !g_bTeamKnifeRoundStarted && team == 1 && g_iWinner != 0 && g_iLoser != 0)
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
            SetEntProp(client, Prop_Send, "m_iClass", GetRandomInt(1, 4));
            CS_RespawnPlayer(client);
            
            if (g_iCaptainCT != 0)
            {
                Captains_Start1v1Fight();
                
                int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
                int inGameCount = GetClientCountTeam(2) + GetClientCountTeam(3);
                if (inGameCount >= minReady)
                {
                    Captains_StartMatchPhase();
                }
            }
        }
    }
    else if (team == 3)
    {
        if (g_iCaptainCT == 0)
        {
            g_iCaptainCT = client;
            SetEntProp(client, Prop_Send, "m_iClass", GetRandomInt(1, 4));
            CS_RespawnPlayer(client);
            
            if (g_iCaptainT != 0)
            {
                Captains_Start1v1Fight();
                
                int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
                int inGameCount = GetClientCountTeam(2) + GetClientCountTeam(3);
                if (inGameCount >= minReady)
                {
                    Captains_StartMatchPhase();
                }
            }
        }
    }
    else
    {
        if ((g_bCaptainsModeActive && !g_bCaptainsChosen) || (g_bCaptainsChosen && !g_bCaptainsPlayed && !g_bTeamKnifeRoundStarted && g_iWinner != 0 && g_iLoser != 0))
        {
            if (g_iWinner == client || g_iLoser == client)
            {
                Captains_ResetState();
                CheckCaptainActivation();
                return Plugin_Continue;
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
        
        if (g_iCaptainCT == client)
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
            CreateTimer(0.1, Timer_ForceMoneyZero, GetClientUserId(client));
            CreateTimer(0.5, Timer_ForceMoneyZero, GetClientUserId(client));
            
            if (g_iCaptainT != 0 && g_iCaptainCT != 0 && IsPlayerAlive(g_iCaptainT) && IsPlayerAlive(g_iCaptainCT))
            {
                if (g_b1v1FightLive)
                {
                    CreateTimer(0.5, Timer_TeleportCaptains);
                }
            }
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
        
        DisplayPlayersToClient(g_iWinner);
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
        CreateTimer(0.1, Timer_ForceKnife, GetClientUserId(client));
    }
}

void DisplayPlayersToClient(int client)
{
    if (client == 0 || !IsClientInGame(client))
        return;
        
        g_iLastChoose = client;
    
    Menu menu = new Menu(Handler_SelectPlayer);
    menu.SetTitle("%T\n ", "SelectPlayer", client);
    menu.ExitButton = false;
    
    int count = FillMenuBySpectators(menu, client);
    
    int minReady = (g_cvMinReady != null) ? g_cvMinReady.IntValue : 10;
    int inGameCount = GetClientCountTeam(2) + GetClientCountTeam(3);
    
    if (count == 0 || inGameCount >= minReady)
    {
        delete menu;
        
        if (inGameCount < minReady)
        {
            PrintCenterTextAll("%t", "Not enough", minReady - inGameCount);
            g_bCaptainsModeActive = false;
            g_bCaptainsChosen = true;
        }
        else
        {
            Captains_StartMatchPhase();
        }
        
        return;
    }
    
    menu.Display(client, 4);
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
    g_bCaptainsModeActive = true;
    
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
            CPrintToChat(param1, "%s %T", PREFIX, "Player left the game", param1);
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
                ForcePlayerTeamAndSpawn(target, 3);
            else
                ForcePlayerTeamAndSpawn(target, 2);
                
            Captains_StartMatchPhase();
        }
    }
    else if (action == MenuAction_End)
    {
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
        ForcePlayerTeamAndSpawn(target, winner_team);
        winner_count++;
        
        if (looser_count < winner_count)
            DisplayPlayersToClient(g_iLoser);
        else
            DisplayPlayersToClient(g_iWinner);
    }
    else if (g_iLoser == chooser)
    {
        if (looser_count >= winner_count)
        {
            DisplayPlayersToClient(g_iWinner);
            return;
        }
        ForcePlayerTeamAndSpawn(target, looser_team);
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
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) == team)
            count++;
    }
    return count;
}

int GetRealClientCount()
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            count++;
        }
    }
    return count;
}

public Action Command_TeamName(int client, int args)
{
    if (client == 0 || !IsClientInGame(client))
        return Plugin_Handled;

    if (g_iCaptainT == 0 && g_iCaptainCT == 0)
    {
        CPrintToChat(client, "%s Captain mode was not used or captains are not set.", PREFIX);
        return Plugin_Handled;
    }

    if (!g_bCaptainsPlayed)
    {
        CPrintToChat(client, "%s You can only change the team name after the match has officially started!", PREFIX);
        return Plugin_Handled;
    }

    if (client != g_iCaptainT && client != g_iCaptainCT)
    {
        CPrintToChat(client, "%s Only captains can change the team name!", PREFIX);
        return Plugin_Handled;
    }

    if (args < 1)
    {
        CPrintToChat(client, "%s Usage: !c <Team Name>", PREFIX);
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
        CPrintToChatAll("%s Terrorist team name set to: \x03%s", PREFIX, name);
    }
    else if (team == 3)
    {
        ConVar cvCTName = FindConVar("wm_ct");
        if (cvCTName != null) cvCTName.SetString(name);
        else ServerCommand("wm_ct \"%s\"", name);
        CPrintToChatAll("%s Counter-Terrorist team name set to: \x03%s", PREFIX, name);
    }
    else
    {
        CPrintToChat(client, "%s You must be on a team to change its name.", PREFIX);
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


void TriggerKnifeVote(int winner)
{
    int captain = 0;
    
    if (winner == 2 && g_iCaptainT != 0 && IsClientInGame(g_iCaptainT))
    {
        captain = g_iCaptainT;
    }
    else if (winner == 3 && g_iCaptainCT != 0 && IsClientInGame(g_iCaptainCT))
    {
        captain = g_iCaptainCT;
    }
    
    if (captain == 0)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && GetClientTeam(i) == winner && !IsFakeClient(i))
            {
                captain = i;
                break;
            }
        }
    }
    
    if (captain != 0)
    {
        CPrintToChatAll("%s %t", PREFIX, "Captain Choosing", captain);
        ShowVoteMenu(captain);
    }
    else
    {
        ForceLiveMatch();
    }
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
        char info[32];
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
            CreateTimer(1.0, Timer_ReopenVoteMenu, param1);
        }
        else
        {
            CPrintToChatAll("%s %t", PREFIX, "Knife Vote Stay Chosen");
            CreateTimer(2.0, Timer_ForceLive);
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
    CPrintToChatAll("%s %t", PREFIX, "Knife Vote Live");
    ServerCommand("forcestart");
}

void ForcePlayerTeamAndSpawn(int client, int team)
{
    if (client == 0 || !IsClientInGame(client)) return;
    
    SetEntProp(client, Prop_Send, "m_iClass", GetRandomInt(1, 4));
    ShowVGUIPanel(client, "class_ter", INVALID_HANDLE, false);
    ShowVGUIPanel(client, "class_ct", INVALID_HANDLE, false);
    ShowVGUIPanel(client, "team", INVALID_HANDLE, false);
    
    CS_SwitchTeam(client, team);
}

public Action Timer_ForceMoneyZero(Handle timer, int userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client))
    {
        SetEntProp(client, Prop_Send, "m_iAccount", 0);
    }
    return Plugin_Handled;
}

void Captains_StartMatchPhase()
{
    g_bCaptainsModeActive = false;
    g_bCaptainsChosen = true;
    
    ConVar cvAutoKnife = FindConVar("wm_auto_knife");
    if (cvAutoKnife != null && cvAutoKnife.BoolValue == false)
    {
        ServerCommand("wm_auto_ready 0");
        StartReadyTimer();
    }
    else
    {
        ServerCommand("wm_auto_ready 1");
        ServerCommand("ko3");
    }
}

public bool TraceFilter_IgnorePlayers(int entity, int contentsMask, any data)
{
    return entity > MaxClients;
}

public Action Timer_TeleportCaptains(Handle timer)
{
    if (g_iCaptainT > 0 && g_iCaptainCT > 0 && IsClientInGame(g_iCaptainT) && IsClientInGame(g_iCaptainCT) && IsPlayerAlive(g_iCaptainT) && IsPlayerAlive(g_iCaptainCT))
    {
        float vStart[3], vEnd[3], vAngle[3];
        GetClientAbsOrigin(g_iCaptainCT, vStart);
        GetClientEyeAngles(g_iCaptainCT, vAngle);
        vStart[2] += 10.0;
        
        float vDirs[4];
        vDirs[0] = vAngle[1];
        vDirs[1] = vAngle[1] + 180.0;
        vDirs[2] = vAngle[1] + 90.0;
        vDirs[3] = vAngle[1] - 90.0;
        
        float mins[3] = {-16.0, -16.0, 0.0};
        float maxs[3] = {16.0, 16.0, 72.0};
        
        for (int i = 0; i < 4; i++)
        {
            vEnd[0] = vStart[0] + (250.0 * Cosine(DegToRad(vDirs[i])));
            vEnd[1] = vStart[1] + (250.0 * Sine(DegToRad(vDirs[i])));
            vEnd[2] = vStart[2];
            
            Handle trace = TR_TraceHullFilterEx(vStart, vEnd, mins, maxs, MASK_PLAYERSOLID, TraceFilter_IgnorePlayers);
            bool bHit = TR_DidHit(trace);
            delete trace;
            
            if (!bHit)
            {
                float angT[3];
                angT[0] = 0.0;
                angT[1] = vDirs[i] + 180.0;
                angT[2] = 0.0;
                
                TeleportEntity(g_iCaptainT, vEnd, angT, NULL_VECTOR);
                break;
            }
        }
    }
    return Plugin_Stop;
}

void Captains_Start1v1Fight()
{
    g_iAutoSelectCountdown = -1;
    g_b1v1FightLive = false;
    ServerCommand("mp_restartgame 1");
    PrintCenterTextAll("1 VS 1 CAPTAINS FIGHT!");
    CPrintToChatAll("%s {green}1 VS 1 CAPTAINS FIGHT!", PREFIX);
    CreateTimer(1.5, Timer_SecondRestart1v1);
}

public Action Timer_SecondRestart1v1(Handle timer)
{
    g_b1v1FightLive = true;
    ServerCommand("mp_restartgame 1");
    PrintCenterTextAll("FIGHT!");
    return Plugin_Stop;
}
