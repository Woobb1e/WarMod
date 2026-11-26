#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>
#include <warmod>

/* Chat prefix */
#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{white}"

#define MAX_DISCONNECTED_ENTRIES 16

public Plugin myinfo = 
{
    name = "WarMod Manager - Ask System",
    author = "insta: @kam.mouh",
    description = "Allows a player to ask a spectator to replace them",
    version = "1.9",
    url = "https://github.com/kam19m"
};

native bool Warmod_IsCaptain(int client);
native bool Warmod_AFK_IsClientAFK(int client);
native bool Warmod_AFK_ShouldBlockSlotRecover();
native void Warmod_Helper_SuppressClassMenu(int client);

public void __pl_warmod_manager_captain_SetNTVOptional()
{
    MarkNativeAsOptional("Warmod_IsCaptain");
}

enum struct DisconnectedPlayer
{
    char auth[64];
    char name[MAX_NAME_LENGTH];
    int team;
    int disconnectTime;
    int frags;
    int deaths;
    int money;
    int playerClass;
    bool replaced;
    int replacementUserId;
    char replacementAuth[64];
    bool active;
}

DisconnectedPlayer g_DiscPlayers[MAX_DISCONNECTED_ENTRIES];

ConVar g_cvAllowAsk;
ConVar g_cvAskCommand;
ConVar g_cvReconnectTime;
ConVar g_cvMaxPlayers = null;

int g_iReplaceTarget[MAXPLAYERS + 1];      
int g_iReplaceDiscIdx[MAXPLAYERS + 1];     
bool g_bReplaceIsAFK[MAXPLAYERS + 1];
bool g_bInReclaimPrompt[MAXPLAYERS + 1];
bool g_bReclaimPromptPending[MAXPLAYERS + 1];
bool g_bSuppressDisconnectRecord[MAXPLAYERS + 1];
Handle g_hAskTimeoutTimer[MAXPLAYERS + 1];
int g_iClientUserId[MAXPLAYERS + 1];
bool g_bIsMatchLive = false;

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    CreateNative("Warmod_Ask_OfferAFKReplace", Native_OfferAFKReplace);
    CreateNative("Warmod_Ask_CancelAFK", Native_CancelAFK);
    CreateNative("Warmod_Ask_HasOpenPrompt", Native_HasOpenPrompt);

    MarkNativeAsOptional("Warmod_IsCaptain");
    MarkNativeAsOptional("Warmod_AFK_IsClientAFK");
    MarkNativeAsOptional("Warmod_AFK_ShouldBlockSlotRecover");
    MarkNativeAsOptional("Warmod_Helper_SuppressClassMenu");
    MarkNativeAsOptional("Warmod_SetPlayerSpawnedThisRound");

    RegPluginLibrary("warmod_manager_ask");
    return APLRes_Success;
}

public void OnPluginStart()
{
    LoadTranslations("warmod_manager/ask");
    LoadTranslations("core.phrases");

    g_cvAllowAsk = CreateConVar("wm_replace_allow_ask", "1", "Allows a player to ask a spectator to replace him");
    g_cvAskCommand = CreateConVar("wm_replace_ask_command", "ask", "Command to listen to. (ex. !ask, /ask, .ask)");
    g_cvReconnectTime = CreateConVar("wm_replace_reconnect_time", "90", "Max seconds a disconnected player has to reclaim his place");
    g_cvMaxPlayers = FindConVar("wm_max_players");

    AddCommandListener(Command_Say, "say");
    AddCommandListener(Command_Say, "say_team");
    HookEvent("player_team", Event_PlayerTeam, EventHookMode_Post);

    for (int i = 1; i <= MaxClients; i++)
    {
        g_iReplaceDiscIdx[i] = -1;
        g_hAskTimeoutTimer[i] = null;
        g_bReclaimPromptPending[i] = false;
        if (IsClientConnected(i))
        {
            g_iClientUserId[i] = GetClientUserId(i);
        }
    }

    ClearDisconnectedPlayers();
}

public void OnAllPluginsLoaded()
{
    if (g_cvMaxPlayers == null)
    {
        g_cvMaxPlayers = FindConVar("wm_max_players");
    }
}

bool IsOneVsOneMatch()
{
    if (g_cvMaxPlayers == null)
    {
        g_cvMaxPlayers = FindConVar("wm_max_players");
    }
    if (g_cvMaxPlayers == null)
    {
        return false;
    }
    int maxPlayers = g_cvMaxPlayers.IntValue;
    return (maxPlayers > 0 && maxPlayers <= 2);
}

int GetMaxTeamPlayers()
{
    if (g_cvMaxPlayers == null)
    {
        g_cvMaxPlayers = FindConVar("wm_max_players");
    }
    if (g_cvMaxPlayers == null)
    {
        return 0;
    }
    int maxPlayers = g_cvMaxPlayers.IntValue;
    if (maxPlayers <= 0)
    {
        return 0;
    }
    int perTeam = maxPlayers / 2;
    return (perTeam < 1) ? 1 : perTeam;
}

int CountTeamHumansExcluding(int team, int excludeClient = 0)
{
    int count = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != excludeClient && IsClientInGame(i) && !IsFakeClient(i) && !IsClientSourceTV(i) && GetClientTeam(i) == team)
        {
            count++;
        }
    }
    return count;
}

bool IsReplacementHoldingSlot(int discIdx, int returningClient = 0)
{
    int replacer = GetClientOfUserId(g_DiscPlayers[discIdx].replacementUserId);
    if (replacer <= 0 || replacer == returningClient || !IsClientInGame(replacer) || IsFakeClient(replacer))
    {
        return false;
    }
    return (GetClientTeam(replacer) == g_DiscPlayers[discIdx].team);
}

int FindActiveTakenSpotForClient(int client)
{
    if (!g_bIsMatchLive || IsOneVsOneMatch())
    {
        return -1;
    }

    if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
    {
        return -1;
    }

    char auth[64];
    GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth));
    if (auth[0] == '\0' || StrEqual(auth, "BOT"))
    {
        return -1;
    }

    int now = GetTime();
    int maxTime = g_cvReconnectTime.IntValue;
    int maxPerTeam = GetMaxTeamPlayers();

    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        if (!g_DiscPlayers[i].active || !StrEqual(g_DiscPlayers[i].auth, auth, false))
        {
            continue;
        }

        if ((now - g_DiscPlayers[i].disconnectTime) > maxTime)
        {
            continue;
        }

        if (!g_DiscPlayers[i].replaced || !IsReplacementHoldingSlot(i, client))
        {
            continue;
        }

        if (maxPerTeam > 0 && CountTeamHumansExcluding(g_DiscPlayers[i].team, client) < maxPerTeam)
        {
            continue;
        }

        return i;
    }

    return -1;
}

bool IsUserAssignedAsReplacementOnTeam(int userId, int team)
{
    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        if (g_DiscPlayers[i].active && g_DiscPlayers[i].team == team && g_DiscPlayers[i].replaced && g_DiscPlayers[i].replacementUserId == userId)
        {
            return true;
        }
    }
    return false;
}

public void Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
    if (!g_bIsMatchLive || IsOneVsOneMatch())
    {
        return;
    }

    int client = GetClientOfUserId(event.GetInt("userid"));
    if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client) || IsClientSourceTV(client))
    {
        return;
    }

    int oldTeam = event.GetInt("oldteam");
    int newTeam = event.GetInt("team");
    if (oldTeam == newTeam)
    {
        return;
    }

    char auth[64];
    GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth));

    int userId = GetClientUserId(client);
    if (oldTeam > CS_TEAM_SPECTATOR && newTeam != oldTeam)
    {
        for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
        {
            if (g_DiscPlayers[i].active && g_DiscPlayers[i].replaced && g_DiscPlayers[i].replacementUserId == userId)
            {
                g_DiscPlayers[i].replaced = false;
                g_DiscPlayers[i].replacementUserId = 0;
                g_DiscPlayers[i].replacementAuth[0] = '\0';
            }
        }
    }

    if (newTeam == CS_TEAM_SPECTATOR)
    {
        if (auth[0] != '\0' && !StrEqual(auth, "BOT"))
        {
            int now = GetTime();
            int maxTime = g_cvReconnectTime.IntValue;
            int maxPerTeam = GetMaxTeamPlayers();

            int discIdx = FindActiveTakenSpotForClient(client);
            if (discIdx != -1)
            {
                if (!g_bInReclaimPrompt[client] && !g_bReclaimPromptPending[client])
                {
                    g_bReclaimPromptPending[client] = true;
                    CreateTimer(0.35, Timer_PromptReconnectingPlayer, userId, TIMER_FLAG_NO_MAPCHANGE);
                }
                return;
            }

            for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
            {
                if (g_DiscPlayers[i].active && StrEqual(g_DiscPlayers[i].auth, auth, false) && (now - g_DiscPlayers[i].disconnectTime) > maxTime)
                {
                    bool wasTaken = g_DiscPlayers[i].replaced && IsReplacementHoldingSlot(i, client)
                        && (maxPerTeam <= 0 || CountTeamHumansExcluding(g_DiscPlayers[i].team, client) >= maxPerTeam);
                    g_DiscPlayers[i].active = false;
                    if (wasTaken)
                    {
                        CreateTimer(0.35, Timer_InformReconnectExpired, userId, TIMER_FLAG_NO_MAPCHANGE);
                    }
                    break;
                }
            }
        }
        return;
    }

    if (newTeam == CS_TEAM_T || newTeam == CS_TEAM_CT)
    {
        g_bReclaimPromptPending[client] = false;

        if (auth[0] != '\0' && !StrEqual(auth, "BOT"))
        {
            ClearDisconnectedEntryByAuth(auth);
        }

        if (oldTeam <= CS_TEAM_SPECTATOR)
        {
            int maxPerTeam = GetMaxTeamPlayers();
            if (maxPerTeam > 0 && (CountTeamHumansExcluding(newTeam, client) + 1) >= maxPerTeam)
            {
                if (!IsUserAssignedAsReplacementOnTeam(userId, newTeam))
                {
                    int now = GetTime();
                    int maxTime = g_cvReconnectTime.IntValue;
                    int bestIdx = -1;
                    int bestTime = -1;

                    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
                    {
                        if (!g_DiscPlayers[i].active || g_DiscPlayers[i].replaced || g_DiscPlayers[i].team != newTeam)
                        {
                            continue;
                        }
                        if ((now - g_DiscPlayers[i].disconnectTime) > maxTime)
                        {
                            continue;
                        }
                        if (auth[0] != '\0' && StrEqual(g_DiscPlayers[i].auth, auth, false))
                        {
                            continue;
                        }
                        if (g_DiscPlayers[i].disconnectTime >= bestTime)
                        {
                            bestTime = g_DiscPlayers[i].disconnectTime;
                            bestIdx = i;
                        }
                    }

                    if (bestIdx != -1)
                    {
                        g_DiscPlayers[bestIdx].replaced = true;
                        g_DiscPlayers[bestIdx].replacementUserId = userId;
                        if (auth[0] != '\0')
                        {
                            strcopy(g_DiscPlayers[bestIdx].replacementAuth, sizeof(g_DiscPlayers[].replacementAuth), auth);
                        }
                    }
                }
            }
        }
    }
}

public void OnLiveOn3() 
{ 
    ClearDisconnectedPlayers();
    g_bIsMatchLive = true; 
}

public void OnResetMatch() 
{ 
    ClearDisconnectedPlayers();
    g_bIsMatchLive = false; 
}

public void OnEndMatch() 
{ 
    ClearDisconnectedPlayers();
    g_bIsMatchLive = false; 
}

public void Warmod_OnWarmup() 
{ 
    ClearDisconnectedPlayers();
    g_bIsMatchLive = false; 
}

public void Warmod_OnMatchCancelled() 
{ 
    ClearDisconnectedPlayers();
    g_bIsMatchLive = false; 
}

void ClearDisconnectedPlayers()
{
    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        g_DiscPlayers[i].active = false;
        g_DiscPlayers[i].replaced = false;
        g_DiscPlayers[i].replacementUserId = 0;
        g_DiscPlayers[i].auth[0] = '\0';
        g_DiscPlayers[i].name[0] = '\0';
        g_DiscPlayers[i].replacementAuth[0] = '\0';
    }

    for (int i = 1; i <= MaxClients; i++)
    {
        g_bInReclaimPrompt[i] = false;
        g_bReclaimPromptPending[i] = false;
    }
}

public void OnClientConnected(int client)
{
    g_iClientUserId[client] = GetClientUserId(client);
    g_bInReclaimPrompt[client] = false;
    g_bReclaimPromptPending[client] = false;
    g_bSuppressDisconnectRecord[client] = false;
    ClearAskStateForSpectator(client);
}

public void OnClientPutInServer(int client)
{
    g_iClientUserId[client] = GetClientUserId(client);
    g_bInReclaimPrompt[client] = false;
    g_bReclaimPromptPending[client] = false;
    g_bSuppressDisconnectRecord[client] = false;
    ClearAskStateForSpectator(client);
}

public void OnClientPostAdminCheck(int client)
{
    g_iClientUserId[client] = GetClientUserId(client);

    if (!g_bIsMatchLive || IsFakeClient(client) || IsOneVsOneMatch())
        return;

    char auth[64];
    GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth));
    if (auth[0] == '\0' || StrEqual(auth, "BOT"))
        return;

    int now = GetTime();
    int maxTime = g_cvReconnectTime.IntValue;
    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        if (g_DiscPlayers[i].active && StrEqual(g_DiscPlayers[i].auth, auth, false) && (now - g_DiscPlayers[i].disconnectTime) > maxTime)
        {
            if (!g_DiscPlayers[i].replaced)
            {
                g_DiscPlayers[i].active = false;
            }
            break;
        }
    }
}

public void OnClientDisconnect(int client)
{
    bool suppressRecord = g_bSuppressDisconnectRecord[client];
    g_bSuppressDisconnectRecord[client] = false;
    g_bInReclaimPrompt[client] = false;
    g_bReclaimPromptPending[client] = false;
    ClearAskStateForSpectator(client);
    
    int userId = g_iClientUserId[client];
    g_iClientUserId[client] = 0;

    if (userId == 0 && IsClientConnected(client))
    {
        userId = GetClientUserId(client);
    }

    if (userId > 0)
    {
        CancelAsksForTarget(userId, false);

        for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
        {
            if (g_DiscPlayers[i].active && g_DiscPlayers[i].replaced && g_DiscPlayers[i].replacementUserId == userId)
            {
                g_DiscPlayers[i].replaced = false;
                g_DiscPlayers[i].replacementUserId = 0;
                g_DiscPlayers[i].replacementAuth[0] = '\0';
            }
        }
    }

    if (!suppressRecord && g_bIsMatchLive && !IsOneVsOneMatch() && !IsFakeClient(client) && IsClientInGame(client))
    {
        int team = GetClientTeam(client);
        if (team == CS_TEAM_T || team == CS_TEAM_CT)
        {
            char auth[64];
            GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth));
            if (auth[0] != '\0' && !StrEqual(auth, "BOT"))
            {
                int discIdx = -1;
                for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
                {
                    if (g_DiscPlayers[i].active && StrEqual(g_DiscPlayers[i].auth, auth, false))
                    {
                        discIdx = i;
                        break;
                    }
                }

                if (discIdx == -1)
                {
                    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
                    {
                        if (!g_DiscPlayers[i].active)
                        {
                            discIdx = i;
                            break;
                        }
                    }
                }

                if (discIdx != -1)
                {
                    strcopy(g_DiscPlayers[discIdx].auth, sizeof(g_DiscPlayers[].auth), auth);
                    GetClientName(client, g_DiscPlayers[discIdx].name, sizeof(g_DiscPlayers[].name));
                    g_DiscPlayers[discIdx].team = team;
                    g_DiscPlayers[discIdx].disconnectTime = GetTime();
                    g_DiscPlayers[discIdx].frags = GetClientFrags(client);
                    g_DiscPlayers[discIdx].deaths = GetClientDeaths(client);
                    g_DiscPlayers[discIdx].money = HasEntProp(client, Prop_Send, "m_iAccount") ? GetEntProp(client, Prop_Send, "m_iAccount") : 800;
                    
                    int pClass = HasEntProp(client, Prop_Send, "m_iClass") ? GetEntProp(client, Prop_Send, "m_iClass") : 1;
                    if (pClass <= 0 || pClass > 4) pClass = 1;
                    g_DiscPlayers[discIdx].playerClass = pClass;

                    g_DiscPlayers[discIdx].replaced = false;
                    g_DiscPlayers[discIdx].replacementUserId = 0;
                    g_DiscPlayers[discIdx].replacementAuth[0] = '\0';
                    g_DiscPlayers[discIdx].active = true;

                    CreateTimer(0.5, Timer_AutoOpenDisconnectAsk, discIdx, TIMER_FLAG_NO_MAPCHANGE);
                }
            }
        }
    }
}

public Action Command_Say(int client, const char[] command, int args)
{
    if (client == 0 || !IsClientInGame(client))
        return Plugin_Continue;

    char text[32];
    GetCmdArgString(text, sizeof(text));
    StripQuotes(text);

    char askCmd[32];
    g_cvAskCommand.GetString(askCmd, sizeof(askCmd));

    char checkCmd[32], checkCmd2[32], checkCmd3[32];
    Format(checkCmd, sizeof(checkCmd), "!%s", askCmd);
    Format(checkCmd2, sizeof(checkCmd2), "/%s", askCmd);
    Format(checkCmd3, sizeof(checkCmd3), ".%s", askCmd);

    if (StrEqual(text, askCmd, false) || StrEqual(text, checkCmd, false) || StrEqual(text, checkCmd2, false) || StrEqual(text, checkCmd3, false)
        || StrEqual(text, "replace", false) || StrEqual(text, "!replace", false) || StrEqual(text, "/replace", false) || StrEqual(text, ".replace", false)
        || StrEqual(text, "reclaim", false) || StrEqual(text, "!reclaim", false) || StrEqual(text, "/reclaim", false) || StrEqual(text, ".reclaim", false)
        || StrEqual(text, "back", false) || StrEqual(text, "!back", false) || StrEqual(text, "/back", false) || StrEqual(text, ".back", false))
    {
        if (!g_bIsMatchLive)
        {
            WM_CPrintToChat(client, "%t", "Match not live");
            return Plugin_Handled;
        }

        if (!g_cvAllowAsk.BoolValue)
        {
            WM_CPrintToChat(client, "%t", "Feature disabled");
            return Plugin_Handled;
        }

        int team = GetClientTeam(client);
        if (team > 1) 
        {
            CheckTeamAsk(client);
        }
        else
        {
            CheckSpectatorReclaim(client);
        }
    }
    return Plugin_Continue;
}

void CheckTeamAsk(int client)
{
    int team = GetClientTeam(client);
    
    int unreplacedCount = 0;
    int lastDiscIdx = -1;
    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        if (g_DiscPlayers[i].active && !g_DiscPlayers[i].replaced && g_DiscPlayers[i].team == team)
        {
            unreplacedCount++;
            lastDiscIdx = i;
        }
    }

    if (unreplacedCount == 0)
    {
        AttemptAsk(client);
        return;
    }

    if (unreplacedCount == 1)
    {
        Menu menu = new Menu(Handler_TeamAskChoiceMenu);
        menu.SetTitle("%T\n ", "SelectSpectator", client);

        char optDisc[64], optSelf[64], infoDisc[16];
        if (TranslationPhraseExists("Replace Disconnected Option"))
            Format(optDisc, sizeof(optDisc), "%T", "Replace Disconnected Option", client, g_DiscPlayers[lastDiscIdx].name);
        else
            Format(optDisc, sizeof(optDisc), "Replace disconnected: %s", g_DiscPlayers[lastDiscIdx].name);

        if (TranslationPhraseExists("Replace Me Option"))
            Format(optSelf, sizeof(optSelf), "%T", "Replace Me Option", client);
        else
            Format(optSelf, sizeof(optSelf), "Ask someone to replace ME");
        Format(infoDisc, sizeof(infoDisc), "disc:%d", lastDiscIdx);

        menu.AddItem(infoDisc, optDisc);
        menu.AddItem("self", optSelf);
        menu.Display(client, 20);
        return;
    }

    Menu menu = new Menu(Handler_TeamAskChoiceMenu);
    menu.SetTitle("%T\n ", "SelectSpectator", client);

    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        if (g_DiscPlayers[i].active && !g_DiscPlayers[i].replaced && g_DiscPlayers[i].team == team)
        {
            char optDisc[64], infoDisc[16];
            if (TranslationPhraseExists("Replace Disconnected Option"))
                Format(optDisc, sizeof(optDisc), "%T", "Replace Disconnected Option", client, g_DiscPlayers[i].name);
            else
                Format(optDisc, sizeof(optDisc), "Replace disconnected: %s", g_DiscPlayers[i].name);
            Format(infoDisc, sizeof(infoDisc), "disc:%d", i);
            menu.AddItem(infoDisc, optDisc);
        }
    }
    char optSelf[64];
    if (TranslationPhraseExists("Replace Me Option"))
        Format(optSelf, sizeof(optSelf), "%T", "Replace Me Option", client);
    else
        Format(optSelf, sizeof(optSelf), "Ask someone to replace ME");
    menu.AddItem("self", optSelf);
    menu.Display(client, 20);
}

public int Handler_TeamAskChoiceMenu(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char info[16];
        menu.GetItem(param2, info, sizeof(info));

        if (StrEqual(info, "self"))
        {
            AttemptAsk(param1);
        }
        else if (strncmp(info, "disc:", 5) == 0)
        {
            int discIdx = StringToInt(info[5]);
            if (discIdx >= 0 && discIdx < MAX_DISCONNECTED_ENTRIES && g_DiscPlayers[discIdx].active && !g_DiscPlayers[discIdx].replaced)
            {
                OpenDisconnectAskMenu(param1, discIdx);
            }
            else
            {
                if (TranslationPhraseExists("Spot already filled"))
                    WM_CPrintToChat(param1, "%t", "Spot already filled");
                else
                    WM_CPrintToChat(param1, "{white}This spot has already been filled by another player.");
            }
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

void CheckSpectatorReclaim(int client)
{
    if (IsOneVsOneMatch())
    {
        if (TranslationPhraseExists("No spot to reclaim"))
            WM_CPrintToChat(client, "%t", "No spot to reclaim");
        else
            WM_CPrintToChat(client, "{white}You do not have a reserved spot to reclaim.");
        return;
    }

    char auth[64];
    GetClientAuthId(client, AuthId_Steam2, auth, sizeof(auth));

    int discIdx = FindActiveTakenSpotForClient(client);
    if (discIdx != -1)
    {
        int elapsed = GetTime() - g_DiscPlayers[discIdx].disconnectTime;
        int maxTime = g_cvReconnectTime.IntValue;
        int remaining = maxTime - elapsed;
        int menuTime = (remaining < 20) ? remaining : 20;
        if (menuTime < 5) menuTime = 5;
        ShowReclaimPanel(client, discIdx, menuTime);
        return;
    }

    int now = GetTime();
    int maxTime = g_cvReconnectTime.IntValue;
    int maxPerTeam = GetMaxTeamPlayers();
    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        if (g_DiscPlayers[i].active && StrEqual(g_DiscPlayers[i].auth, auth, false) && (now - g_DiscPlayers[i].disconnectTime) > maxTime)
        {
            bool wasTaken = g_DiscPlayers[i].replaced && IsReplacementHoldingSlot(i, client)
                && (maxPerTeam <= 0 || CountTeamHumansExcluding(g_DiscPlayers[i].team, client) >= maxPerTeam);
            g_DiscPlayers[i].active = false;
            if (wasTaken)
            {
                if (TranslationPhraseExists("Reconnect expired"))
                    WM_CPrintToChat(client, "%t", "Reconnect expired");
                else
                    WM_CPrintToChat(client, "{white}Your reconnect window to reclaim your spot has expired.");
                return;
            }
            break;
        }
    }

    if (TranslationPhraseExists("No spot to reclaim"))
        WM_CPrintToChat(client, "%t", "No spot to reclaim");
    else
        WM_CPrintToChat(client, "{white}You do not have a reserved spot to reclaim.");
}

public Action Timer_AutoOpenDisconnectAsk(Handle timer, any discIdx)
{
    if (!g_bIsMatchLive)
        return Plugin_Stop;

    if (discIdx < 0 || discIdx >= MAX_DISCONNECTED_ENTRIES || !g_DiscPlayers[discIdx].active || g_DiscPlayers[discIdx].replaced)
        return Plugin_Stop;

    int team = g_DiscPlayers[discIdx].team;

    int availableSpectators = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1)
        {
            availableSpectators++;
        }
    }

    if (availableSpectators == 0)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) == team)
            {
                if (TranslationPhraseExists("No spectators available for replacement"))
                    WM_CPrintToChat(i, "%t", "No spectators available for replacement", g_DiscPlayers[discIdx].name);
                else
                    WM_CPrintToChat(i, "{lightgreen}%s{white} disconnected, but no spectators are available.", g_DiscPlayers[discIdx].name);
            }
        }
        return Plugin_Stop;
    }

    bool bHasCaptain = (GetFeatureStatus(FeatureType_Native, "Warmod_IsCaptain") == FeatureStatus_Available);
    int captain = 0;
    if (bHasCaptain)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) == team && Warmod_IsCaptain(i))
            {
                captain = i;
                break;
            }
        }
    }

    if (captain > 0)
    {
        if (TranslationPhraseExists("Teammate disconnected auto ask"))
            WM_CPrintToChat(captain, "%t", "Teammate disconnected auto ask", g_DiscPlayers[discIdx].name);
        else
            WM_CPrintToChat(captain, "{lightgreen}%s{white} disconnected! Choose a replacement spectator.", g_DiscPlayers[discIdx].name);
        OpenDisconnectAskMenu(captain, discIdx);
    }
    else
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) == team)
            {
                if (TranslationPhraseExists("Teammate disconnected auto ask"))
                    WM_CPrintToChat(i, "%t", "Teammate disconnected auto ask", g_DiscPlayers[discIdx].name);
                else
                    WM_CPrintToChat(i, "{lightgreen}%s{white} disconnected! Choose a replacement spectator.", g_DiscPlayers[discIdx].name);
                OpenDisconnectAskMenu(i, discIdx);
            }
        }
    }

    return Plugin_Stop;
}

void OpenDisconnectAskMenu(int client, int discIdx)
{
    if (client <= 0 || !IsClientInGame(client))
        return;

    Menu menu = new Menu(Handler_DisconnectAskMenu);
    char title[128];
    Format(title, sizeof(title), "%T\n ", "SelectSpectatorForDisc", client, g_DiscPlayers[discIdx].name);
    menu.SetTitle(title);

    char sendAll[64], sendAllInfo[32];
    Format(sendAll, sizeof(sendAll), "%T", "Send to all", client);
    Format(sendAllInfo, sizeof(sendAllInfo), "all:%d", discIdx);

    int availableSpecs = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1 && g_iReplaceTarget[i] == 0)
        {
            availableSpecs++;
        }
    }

    menu.AddItem(sendAllInfo, sendAll, (availableSpecs > 0) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);

    char name[64], info[32];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1)
        {
            GetClientName(i, name, sizeof(name));
            Format(info, sizeof(info), "%d:%d", GetClientUserId(i), discIdx);

            if (g_iReplaceTarget[i] != 0)
            {
                char requested[32];
                Format(requested, sizeof(requested), "%T", "Requested", client);
                Format(name, sizeof(name), "%s [%s]", name, requested);
                menu.AddItem(info, name, ITEMDRAW_DISABLED);
            }
            else
            {
                menu.AddItem(info, name);
            }
        }
    }

    menu.Display(client, MENU_TIME_FOREVER);
}

public int Handler_DisconnectAskMenu(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char info[32];
        menu.GetItem(param2, info, sizeof(info));

        char parts[2][16];
        ExplodeString(info, ":", parts, 2, 16);

        int discIdx = StringToInt(parts[1]);
        if (discIdx < 0 || discIdx >= MAX_DISCONNECTED_ENTRIES || !g_DiscPlayers[discIdx].active || g_DiscPlayers[discIdx].replaced)
        {
            if (TranslationPhraseExists("Spot already filled"))
                WM_CPrintToChat(param1, "%t", "Spot already filled");
            else
                WM_CPrintToChat(param1, "{white}This spot has already been filled by another player.");
            return 0;
        }

        if (StrEqual(parts[0], "all"))
        {
            int askedCount = 0;
            for (int i = 1; i <= MaxClients; i++)
            {
                if (i != param1 && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1 && g_iReplaceTarget[i] == 0)
                {
                    SendAskDisconnectPanel(i, param1, discIdx, false);
                    askedCount++;
                }
            }

            if (askedCount > 0)
            {
                WM_CPrintToChat(param1, "%t", "Asked all");
            }
            else
            {
                WM_CPrintToChat(param1, "%t", "No spectators available");
            }
            return 0;
        }

        int target = GetClientOfUserId(StringToInt(parts[0]));
        if (target == 0 || !IsClientInGame(target))
        {
            WM_CPrintToChat(param1, "%t", "Player left the game");
            OpenDisconnectAskMenu(param1, discIdx);
            return 0;
        }

        SendAskDisconnectPanel(target, param1, discIdx, true);
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

void SendAskDisconnectPanel(int spectator, int asker, int discIdx, bool printChat = true)
{
    ClearAskStateForSpectator(spectator);

    Panel panel = new Panel();
    char buffer[128];
    
    if (TranslationPhraseExists("Wants you to replace disconnected"))
        Format(buffer, sizeof(buffer), "%T", "Wants you to replace disconnected", spectator, g_DiscPlayers[discIdx].name);
    else
        Format(buffer, sizeof(buffer), "Replace disconnected player %s?", g_DiscPlayers[discIdx].name);
    panel.SetTitle(buffer);
    panel.DrawText(" ");
    panel.DrawText("-----------------------------");
    
    Format(buffer, sizeof(buffer), "%T", "Accept", spectator);
    panel.DrawItem(buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Decline", spectator);
    panel.DrawItem(buffer);
    
    panel.DrawText("-----------------------------");
    panel.DrawText(" ");
    
    bool sent = panel.Send(spectator, Handler_AskPanel, 10);
    delete panel;

    if (sent)
    {
        g_iReplaceTarget[spectator] = GetClientUserId(asker);
        g_iReplaceDiscIdx[spectator] = discIdx;
        g_bReplaceIsAFK[spectator] = false;
        g_hAskTimeoutTimer[spectator] = CreateTimer(10.0, Timer_AskTimeout, GetClientUserId(spectator));

        if (printChat && asker > 0 && IsClientInGame(asker))
        {
            WM_CPrintToChat(asker, "%t", "Asked", spectator);
        }
    }
}

void AttemptAsk(int client)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_iReplaceTarget[i] == GetClientUserId(client))
        {
            WM_CPrintToChat(client, "%t", "Already asking");
            return;
        }
    }

    int spectators = 0;
    int availableSpectators = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1)
        {
            spectators++;
            if (g_iReplaceTarget[i] == 0)
            {
                availableSpectators++;
            }
        }
    }

    if (spectators == 0)
    {
        WM_CPrintToChat(client, "%t", "No spectators available");
        return;
    }

    Menu menu = new Menu(Handler_AskMenu);
    menu.SetTitle("%T\n ", "SelectSpectator", client);

    char sendAll[64];
    Format(sendAll, sizeof(sendAll), "%T", "Send to all", client);
    menu.AddItem("all", sendAll, (availableSpectators > 0) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);

    char name[64], id[12];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1)
        {
            GetClientName(i, name, sizeof(name));
            IntToString(GetClientUserId(i), id, sizeof(id));

            if (g_iReplaceTarget[i] != 0)
            {
                char requested[32];
                Format(requested, sizeof(requested), "%T", "Requested", client);
                Format(name, sizeof(name), "%s [%s]", name, requested);
                menu.AddItem(id, name, ITEMDRAW_DISABLED);
            }
            else
            {
                menu.AddItem(id, name);
            }
        }
    }

    menu.Display(client, MENU_TIME_FOREVER);
}

public int Handler_AskMenu(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char info[12];
        menu.GetItem(param2, info, sizeof(info));

        if (StrEqual(info, "all"))
        {
            int askedCount = 0;
            for (int i = 1; i <= MaxClients; i++)
            {
                if (i != param1 && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1 && g_iReplaceTarget[i] == 0)
                {
                    SendAskPanel(i, param1, false);
                    askedCount++;
                }
            }

            if (askedCount > 0)
            {
                WM_CPrintToChat(param1, "%t", "Asked all");
            }
            else
            {
                WM_CPrintToChat(param1, "%t", "No spectators available");
            }
            return 0;
        }

        int target = GetClientOfUserId(StringToInt(info));

        if (target == 0 || !IsClientInGame(target))
        {
            WM_CPrintToChat(param1, "%t", "Player left the game");
            AttemptAsk(param1);
            return 0;
        }

        SendAskPanel(target, param1);
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

void ClearAskStateForSpectator(int client)
{
    g_iReplaceTarget[client] = 0;
    g_iReplaceDiscIdx[client] = -1;
    g_bReplaceIsAFK[client] = false;
    if (g_hAskTimeoutTimer[client] != null)
    {
        delete g_hAskTimeoutTimer[client];
        g_hAskTimeoutTimer[client] = null;
    }
}

void CancelAsksForTarget(int targetUserId, bool onlyAfk = false, int excludeClient = 0)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i == excludeClient)
        {
            continue;
        }

        if (g_iReplaceTarget[i] == targetUserId && (!onlyAfk || g_bReplaceIsAFK[i]))
        {
            bool wasAfk = g_bReplaceIsAFK[i];
            ClearAskStateForSpectator(i);
            if (wasAfk && IsClientInGame(i) && !IsFakeClient(i))
            {
                CancelClientMenu(i);
            }
        }
    }
}

void ClearDisconnectedEntryByAuth(const char[] auth)
{
    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        if (g_DiscPlayers[i].active && StrEqual(g_DiscPlayers[i].auth, auth, false))
        {
            g_DiscPlayers[i].active = false;
            g_DiscPlayers[i].replaced = false;
            g_DiscPlayers[i].replacementUserId = 0;
            g_DiscPlayers[i].replacementAuth[0] = '\0';
        }
    }
}

void RecordReplacedPlayerEntry(int original, int replacement, const char[] auth)
{
    int discIdx = -1;
    for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
    {
        if (g_DiscPlayers[i].active && StrEqual(g_DiscPlayers[i].auth, auth, false))
        {
            discIdx = i;
            break;
        }
    }

    if (discIdx == -1)
    {
        for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
        {
            if (!g_DiscPlayers[i].active)
            {
                discIdx = i;
                break;
            }
        }
    }

    if (discIdx == -1)
    {
        return;
    }

    int pClass = HasEntProp(original, Prop_Send, "m_iClass") ? GetEntProp(original, Prop_Send, "m_iClass") : 1;
    if (pClass <= 0 || pClass > 4)
    {
        pClass = 1;
    }

    strcopy(g_DiscPlayers[discIdx].auth, sizeof(g_DiscPlayers[].auth), auth);
    GetClientName(original, g_DiscPlayers[discIdx].name, sizeof(g_DiscPlayers[].name));
    g_DiscPlayers[discIdx].team = GetClientTeam(original);
    g_DiscPlayers[discIdx].disconnectTime = GetTime();
    g_DiscPlayers[discIdx].frags = GetClientFrags(original);
    g_DiscPlayers[discIdx].deaths = GetClientDeaths(original);
    g_DiscPlayers[discIdx].money = HasEntProp(original, Prop_Send, "m_iAccount") ? GetEntProp(original, Prop_Send, "m_iAccount") : 800;
    g_DiscPlayers[discIdx].playerClass = pClass;
    g_DiscPlayers[discIdx].replaced = true;
    g_DiscPlayers[discIdx].replacementUserId = GetClientUserId(replacement);
    GetClientAuthId(replacement, AuthId_Steam2, g_DiscPlayers[discIdx].replacementAuth, sizeof(g_DiscPlayers[].replacementAuth));
    g_DiscPlayers[discIdx].active = true;
}

void SuppressHelperClassMenu(int client)
{
    if (GetFeatureStatus(FeatureType_Native, "Warmod_Helper_SuppressClassMenu") == FeatureStatus_Available)
    {
        Warmod_Helper_SuppressClassMenu(client);
    }
}

bool IsClientInReconnectWindow(int client)
{
    return (FindActiveTakenSpotForClient(client) != -1);
}

bool IsSpectatorEligibleForAFKAsk(int client, int excludeClient = 0)
{
    return (client != excludeClient
        && client > 0
        && client <= MaxClients
        && IsClientInGame(client)
        && !IsFakeClient(client)
        && GetClientTeam(client) <= 1
        && g_iReplaceTarget[client] == 0
        && !g_bInReclaimPrompt[client]
        && !g_bReclaimPromptPending[client]
        && !IsClientInReconnectWindow(client));
}

public int Native_HasOpenPrompt(Handle plugin, int numParams)
{
    int client = GetNativeCell(1);
    if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
    {
        return false;
    }

    return (g_iReplaceTarget[client] != 0 || g_bInReclaimPrompt[client] || g_bReclaimPromptPending[client] || IsClientInReconnectWindow(client));
}

bool SendAskAFKPanel(int spectator, int afkClient)
{
    if (!IsSpectatorEligibleForAFKAsk(spectator, afkClient))
    {
        return false;
    }

    ClearAskStateForSpectator(spectator);

    Panel panel = new Panel();
    char buffer[128];

    if (TranslationPhraseExists("MenuMessage_AFKReplace"))
        Format(buffer, sizeof(buffer), "%T", "MenuMessage_AFKReplace", spectator, afkClient);
    else
        Format(buffer, sizeof(buffer), "AFK %N must be replaced", afkClient);
    panel.SetTitle(buffer);
    panel.DrawText(" ");
    panel.DrawText("-----------------------------");

    Format(buffer, sizeof(buffer), "%T", "Accept", spectator);
    panel.DrawItem(buffer);

    Format(buffer, sizeof(buffer), "%T", "Decline", spectator);
    panel.DrawItem(buffer);

    panel.DrawText("-----------------------------");
    panel.DrawText(" ");

    bool sent = panel.Send(spectator, Handler_AskPanel, 10);
    delete panel;

    if (sent)
    {
        g_iReplaceTarget[spectator] = GetClientUserId(afkClient);
        g_iReplaceDiscIdx[spectator] = -1;
        g_bReplaceIsAFK[spectator] = true;
        g_hAskTimeoutTimer[spectator] = CreateTimer(10.0, Timer_AskTimeout, GetClientUserId(spectator));
    }

    return sent;
}

public int Native_OfferAFKReplace(Handle plugin, int numParams)
{
    int afkClient = GetNativeCell(1);
    if (!g_bIsMatchLive || afkClient <= 0 || afkClient > MaxClients || !IsClientInGame(afkClient) || IsFakeClient(afkClient))
    {
        return 0;
    }

    int team = GetClientTeam(afkClient);
    if (team != CS_TEAM_T && team != CS_TEAM_CT)
    {
        return 0;
    }

    int offered = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsSpectatorEligibleForAFKAsk(i, afkClient))
        {
            if (SendAskAFKPanel(i, afkClient))
            {
                offered++;
            }
        }
    }
    return offered;
}

public int Native_CancelAFK(Handle plugin, int numParams)
{
    int afkClient = GetNativeCell(1);
    if (afkClient <= 0 || afkClient > MaxClients)
    {
        return 0;
    }

    int targetUserId = g_iClientUserId[afkClient];
    if (targetUserId == 0 && IsClientInGame(afkClient))
    {
        targetUserId = GetClientUserId(afkClient);
    }

    if (targetUserId > 0)
    {
        CancelAsksForTarget(targetUserId, true);
    }
    return 0;
}

void SendAskPanel(int spectator, int asker, bool printChat = true)
{
    ClearAskStateForSpectator(spectator);

    Panel panel = new Panel();
    char buffer[128];
    
    Format(buffer, sizeof(buffer), "%T", "Wants you to replace him", spectator, asker);
    panel.SetTitle(buffer);
    panel.DrawText(" ");
    panel.DrawText("-----------------------------");
    
    Format(buffer, sizeof(buffer), "%T", "Accept", spectator);
    panel.DrawItem(buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Decline", spectator);
    panel.DrawItem(buffer);
    
    panel.DrawText("-----------------------------");
    panel.DrawText(" ");
    
    bool sent = panel.Send(spectator, Handler_AskPanel, 10);
    delete panel;

    if (sent)
    {
        g_iReplaceTarget[spectator] = GetClientUserId(asker);
        g_iReplaceDiscIdx[spectator] = -1;
        g_bReplaceIsAFK[spectator] = false;
        g_hAskTimeoutTimer[spectator] = CreateTimer(10.0, Timer_AskTimeout, GetClientUserId(spectator));

        if (printChat)
        {
            WM_CPrintToChat(asker, "%t", "Asked", spectator);
        }
    }
}

public Action Timer_AskTimeout(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && timer == g_hAskTimeoutTimer[client])
    {
        g_hAskTimeoutTimer[client] = null;
        ClearAskStateForSpectator(client);
    }
    return Plugin_Stop;
}

public int Handler_AskPanel(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        int targetUserId = g_iReplaceTarget[param1];
        int asker = GetClientOfUserId(targetUserId);
        int discIdx = g_iReplaceDiscIdx[param1];
        bool isAfk = g_bReplaceIsAFK[param1];

        ClearAskStateForSpectator(param1);

        if (param2 == 1) // Accept
        {
            if (!g_bIsMatchLive)
                return 0;

            if (isAfk)
            {
                if (GetClientTeam(param1) > 1)
                {
                    return 0;
                }

                if (asker == 0 || !IsClientInGame(asker) || IsFakeClient(asker) || GetClientTeam(asker) <= 1 || !IsPlayerAlive(asker))
                {
                    return 0;
                }

                if (GetFeatureStatus(FeatureType_Native, "Warmod_AFK_IsClientAFK") == FeatureStatus_Available && !Warmod_AFK_IsClientAFK(asker))
                {
                    return 0;
                }

                CancelAsksForTarget(targetUserId, false, param1);

                char askerAuth[64];
                GetClientAuthId(asker, AuthId_Steam2, askerAuth, sizeof(askerAuth));

                bool blockRecover = true;
                if (GetFeatureStatus(FeatureType_Native, "Warmod_AFK_ShouldBlockSlotRecover") == FeatureStatus_Available)
                {
                    blockRecover = Warmod_AFK_ShouldBlockSlotRecover();
                }

                if (askerAuth[0] != '\0' && !StrEqual(askerAuth, "BOT"))
                {
                    if (blockRecover || IsOneVsOneMatch())
                    {
                        ClearDisconnectedEntryByAuth(askerAuth);
                    }
                    else
                    {
                        RecordReplacedPlayerEntry(asker, param1, askerAuth);
                    }
                }

                g_bSuppressDisconnectRecord[asker] = true;
                ReplacePlayers(asker, param1, false);

                if (TranslationPhraseExists("Replaced AFK"))
                    WM_CPrintToChatAll("%t", "Replaced AFK", param1, asker);
                else
                    WM_CPrintToChatAll("{lightgreen}%N{white} has replaced AFK player {lightgreen}%N{white}!", param1, asker);

                char kickReason[128];
                if (TranslationPhraseExists("KickReason_AFKSystem"))
                    Format(kickReason, sizeof(kickReason), "%T", "KickReason_AFKSystem", asker);
                else
                    strcopy(kickReason, sizeof(kickReason), "You have been kicked by AFK system!");

                KickClient(asker, "%s", kickReason);
                return 0;
            }

            if (discIdx >= 0 && discIdx < MAX_DISCONNECTED_ENTRIES)
            {
                if (!g_DiscPlayers[discIdx].active)
                {
                    if (TranslationPhraseExists("Player already returned"))
                        WM_CPrintToChat(param1, "%t", "Player already returned");
                    else
                        WM_CPrintToChat(param1, "{white}The original player has already returned to his spot.");
                    return 0;
                }
                if (g_DiscPlayers[discIdx].replaced)
                {
                    if (TranslationPhraseExists("Spot already filled"))
                        WM_CPrintToChat(param1, "%t", "Spot already filled");
                    else
                        WM_CPrintToChat(param1, "{white}This spot has already been filled by another player.");
                    return 0;
                }
                ReplaceDisconnectedPlayer(param1, discIdx);
            }
            else
            {
                if (asker == 0 || !IsClientInGame(asker) || GetClientTeam(asker) <= 1)
                {
                    return 0;
                }
                ReplacePlayers(asker, param1, true);
            }
        }
        else if (param2 == 2) // Decline
        {
            if (!isAfk && asker > 0 && IsClientInGame(asker))
            {
                WM_CPrintToChat(asker, "%t", "Declined your request", param1);
            }
        }
    }
    else if (action == MenuAction_Cancel)
    {
        if (param1 > 0 && param1 <= MaxClients)
        {
            ClearAskStateForSpectator(param1);
        }
    }
    return 0;
}

void ReplaceDisconnectedPlayer(int spectator, int discIdx)
{
    int team = g_DiscPlayers[discIdx].team;
    int frags = g_DiscPlayers[discIdx].frags;
    int deaths = g_DiscPlayers[discIdx].deaths;
    int money = g_DiscPlayers[discIdx].money;
    int playerClass = g_DiscPlayers[discIdx].playerClass;

    if (playerClass <= 0 || playerClass > 4)
    {
        playerClass = 1;
    }

    if (HasEntProp(spectator, Prop_Send, "m_iClass"))
    {
        SetEntProp(spectator, Prop_Send, "m_iClass", playerClass);
    }
    if (HasEntProp(spectator, Prop_Send, "m_iJoiningState"))
    {
        SetEntProp(spectator, Prop_Send, "m_iJoiningState", 0);
    }

    g_DiscPlayers[discIdx].replaced = true;
    g_DiscPlayers[discIdx].replacementUserId = GetClientUserId(spectator);
    GetClientAuthId(spectator, AuthId_Steam2, g_DiscPlayers[discIdx].replacementAuth, sizeof(g_DiscPlayers[].replacementAuth));

    SuppressHelperClassMenu(spectator);
    CS_SwitchTeam(spectator, team);

    if (HasEntProp(spectator, Prop_Send, "m_iClass"))
    {
        SetEntProp(spectator, Prop_Send, "m_iClass", playerClass);
    }
    if (HasEntProp(spectator, Prop_Send, "m_iJoiningState"))
    {
        SetEntProp(spectator, Prop_Send, "m_iJoiningState", 0);
    }
    if (HasEntProp(spectator, Prop_Data, "m_iFrags"))
    {
        SetEntProp(spectator, Prop_Data, "m_iFrags", frags);
    }
    if (HasEntProp(spectator, Prop_Data, "m_iDeaths"))
    {
        SetEntProp(spectator, Prop_Data, "m_iDeaths", deaths);
    }

    int playerManager = FindEntityByClassname(-1, "cs_player_manager");
    if (playerManager != -1 && IsValidEntity(playerManager))
    {
        if (HasEntProp(playerManager, Prop_Send, "m_iFrags"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iFrags", frags, _, spectator);
        }
        else if (HasEntProp(playerManager, Prop_Send, "m_iKills"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iKills", frags, _, spectator);
        }

        if (HasEntProp(playerManager, Prop_Send, "m_iDeaths"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iDeaths", deaths, _, spectator);
        }
    }
    if (HasEntProp(spectator, Prop_Send, "m_iAccount"))
    {
        SetEntProp(spectator, Prop_Send, "m_iAccount", money);
    }

    SetupDeadSpectator(spectator, team);

    CloseClientVGUIPanels(spectator);
    RequestFrame(Frame_CloseClientPanels, GetClientUserId(spectator));
    CreateTimer(0.1, Timer_CloseClientPanels, GetClientUserId(spectator), TIMER_FLAG_NO_MAPCHANGE);
    CreateTimer(0.3, Timer_CloseClientPanels, GetClientUserId(spectator), TIMER_FLAG_NO_MAPCHANGE);

    if (TranslationPhraseExists("Replaced disconnected"))
        WM_CPrintToChatAll("%t", "Replaced disconnected", spectator, g_DiscPlayers[discIdx].name);
    else
        WM_CPrintToChatAll("{lightgreen}%N{white} has replaced disconnected player {lightgreen}%s{white}!", spectator, g_DiscPlayers[discIdx].name);
}

void ReplacePlayers(int asker, int spectator, bool printChat = true)
{
    int askerUserId = GetClientUserId(asker);
    CancelAsksForTarget(askerUserId, false);

    if (!IsOneVsOneMatch())
    {
        int replacementUserId = GetClientUserId(spectator);
        char replacementAuth[64];
        replacementAuth[0] = '\0';
        GetClientAuthId(spectator, AuthId_Steam2, replacementAuth, sizeof(replacementAuth));
        for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
        {
            if (g_DiscPlayers[i].active && g_DiscPlayers[i].replaced && g_DiscPlayers[i].replacementUserId == askerUserId)
            {
                g_DiscPlayers[i].replacementUserId = replacementUserId;
                strcopy(g_DiscPlayers[i].replacementAuth, sizeof(g_DiscPlayers[].replacementAuth), replacementAuth);
            }
        }
    }

    int team = GetClientTeam(asker);
    int frags = GetClientFrags(asker);
    int deaths = GetClientDeaths(asker);
    int money = GetEntProp(asker, Prop_Send, "m_iAccount");
    int playerClass = GetEntProp(asker, Prop_Send, "m_iClass");
    if (playerClass <= 0 || playerClass > 4)
    {
        playerClass = 1;
    }

    char activeWeapon[64];
    activeWeapon[0] = '\0';
    bool askerAlive = IsPlayerAlive(asker);
    if (askerAlive)
    {
        int activeEnt = GetEntPropEnt(asker, Prop_Send, "m_hActiveWeapon");
        if (activeEnt > MaxClients && IsValidEntity(activeEnt))
        {
            GetEdictClassname(activeEnt, activeWeapon, sizeof(activeWeapon));
        }
    }

    if (HasEntProp(spectator, Prop_Send, "m_iClass"))
    {
        SetEntProp(spectator, Prop_Send, "m_iClass", playerClass);
    }
    if (HasEntProp(spectator, Prop_Send, "m_iJoiningState"))
    {
        SetEntProp(spectator, Prop_Send, "m_iJoiningState", 0);
    }

    SuppressHelperClassMenu(spectator);
    CS_SwitchTeam(spectator, team);

    if (HasEntProp(spectator, Prop_Send, "m_iClass"))
    {
        SetEntProp(spectator, Prop_Send, "m_iClass", playerClass);
    }
    if (HasEntProp(spectator, Prop_Send, "m_iJoiningState"))
    {
        SetEntProp(spectator, Prop_Send, "m_iJoiningState", 0);
    }
    if (HasEntProp(spectator, Prop_Data, "m_iFrags"))
    {
        SetEntProp(spectator, Prop_Data, "m_iFrags", frags);
    }
    if (HasEntProp(spectator, Prop_Data, "m_iDeaths"))
    {
        SetEntProp(spectator, Prop_Data, "m_iDeaths", deaths);
    }

    int playerManager = FindEntityByClassname(-1, "cs_player_manager");
    if (playerManager != -1 && IsValidEntity(playerManager))
    {
        if (HasEntProp(playerManager, Prop_Send, "m_iFrags"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iFrags", frags, _, spectator);
        }
        else if (HasEntProp(playerManager, Prop_Send, "m_iKills"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iKills", frags, _, spectator);
        }

        if (HasEntProp(playerManager, Prop_Send, "m_iDeaths"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iDeaths", deaths, _, spectator);
        }
    }
    if (HasEntProp(spectator, Prop_Send, "m_iAccount"))
    {
        SetEntProp(spectator, Prop_Send, "m_iAccount", money);
    }

    if (IsPlayerAlive(asker))
    {
        int health = GetClientHealth(asker);
        int armor = GetClientArmor(asker);
        bool hasHelmet = HasEntProp(asker, Prop_Send, "m_bHasHelmet") && GetEntProp(asker, Prop_Send, "m_bHasHelmet") != 0;

        float vecPos[3], vecAng[3], vecVeloc[3];
        GetClientAbsOrigin(asker, vecPos);
        GetClientEyeAngles(asker, vecAng);
        GetEntPropVector(asker, Prop_Data, "m_vecVelocity", vecVeloc);

        if (HasEntProp(spectator, Prop_Send, "m_hObserverTarget"))
        {
            SetEntPropEnt(spectator, Prop_Send, "m_hObserverTarget", -1);
        }
        if (HasEntProp(spectator, Prop_Send, "m_iObserverMode"))
        {
            SetEntProp(spectator, Prop_Send, "m_iObserverMode", 0);
        }

        if (GetFeatureStatus(FeatureType_Native, "Warmod_SetPlayerSpawnedThisRound") == FeatureStatus_Available)
        {
            Warmod_SetPlayerSpawnedThisRound(spectator, true);
        }

        CS_RespawnPlayer(spectator);

        SetEntityHealth(spectator, health);
        if (HasEntProp(spectator, Prop_Send, "m_ArmorValue"))
        {
            SetEntProp(spectator, Prop_Send, "m_ArmorValue", armor);
        }
        if (HasEntProp(spectator, Prop_Send, "m_bHasHelmet"))
        {
            SetEntProp(spectator, Prop_Send, "m_bHasHelmet", hasHelmet ? 1 : 0);
        }
        if (GetClientTeam(asker) == CS_TEAM_CT && HasEntProp(asker, Prop_Send, "m_bHasDefuser") && GetEntProp(asker, Prop_Send, "m_bHasDefuser") != 0)
        {
            if (HasEntProp(spectator, Prop_Send, "m_bHasDefuser"))
            {
                SetEntProp(spectator, Prop_Send, "m_bHasDefuser", 1);
            }
        }
        TeleportEntity(spectator, vecPos, vecAng, vecVeloc);

        char weaponsToGive[32][64];
        int weaponClips[32];
        int weaponAmmoTypes[32];
        int weaponReserves[32];
        int weaponCount = 0;
        
        for (int i = 0; i < 5; i++)
        {
            int wep = GetPlayerWeaponSlot(asker, i);
            while (wep != -1 && weaponCount < 32)
            {
                GetEdictClassname(wep, weaponsToGive[weaponCount], sizeof(weaponsToGive[]));
                
                if (StrEqual(weaponsToGive[weaponCount], "weapon_c4", false))
                {
                    CS_DropWeapon(asker, wep, true, false);
                    wep = GetPlayerWeaponSlot(asker, i);
                    continue;
                }
                weaponClips[weaponCount] = GetEntProp(wep, Prop_Send, "m_iClip1");
                int ammoType = GetEntProp(wep, Prop_Send, "m_iPrimaryAmmoType");
                weaponAmmoTypes[weaponCount] = ammoType;
                
                if (ammoType != -1)
                    weaponReserves[weaponCount] = GetEntProp(asker, Prop_Send, "m_iAmmo", _, ammoType);
                else
                    weaponReserves[weaponCount] = -1;
                    
                weaponCount++;
                
                RemovePlayerItem(asker, wep);
                AcceptEntityInput(wep, "Kill");
                wep = GetPlayerWeaponSlot(asker, i);
            }
        }
        
        for (int i = 0; i < 5; i++)
        {
            int wep = GetPlayerWeaponSlot(spectator, i);
            while (wep != -1)
            {
                RemovePlayerItem(spectator, wep);
                AcceptEntityInput(wep, "Kill");
                wep = GetPlayerWeaponSlot(spectator, i);
            }
        }

        for (int i = 0; i < weaponCount; i++)
        {
            int newWep = GivePlayerItem(spectator, weaponsToGive[i]);
            if (newWep != -1)
            {
                if (weaponClips[i] != -1)
                    SetEntProp(newWep, Prop_Send, "m_iClip1", weaponClips[i]);
                    
                if (weaponAmmoTypes[i] != -1 && weaponReserves[i] != -1)
                    SetEntProp(spectator, Prop_Send, "m_iAmmo", weaponReserves[i], _, weaponAmmoTypes[i]);
            }
        }

        if (activeWeapon[0] != '\0')
        {
            FakeClientCommand(spectator, "use %s", activeWeapon);
        }
    }
    else
    {
        SetupDeadSpectator(spectator, team);
    }

    CloseClientVGUIPanels(spectator);
    RequestFrame(Frame_CloseClientPanels, GetClientUserId(spectator));
    CreateTimer(0.1, Timer_CloseClientPanels, GetClientUserId(spectator), TIMER_FLAG_NO_MAPCHANGE);
    CreateTimer(0.3, Timer_CloseClientPanels, GetClientUserId(spectator), TIMER_FLAG_NO_MAPCHANGE);

    ChangeClientTeam(asker, 1); 

    RequestFrame(Frame_CleanAskerRagdoll, GetClientUserId(asker));

    DataPack dpSpec = new DataPack();
    dpSpec.WriteCell(GetClientUserId(asker));
    dpSpec.WriteCell(GetClientUserId(spectator));
    RequestFrame(Frame_SetupAskerSpectate, dpSpec);

    CloseClientVGUIPanels(asker);
    RequestFrame(Frame_CloseClientPanels, GetClientUserId(asker));
    CreateTimer(0.1, Timer_CloseClientPanels, GetClientUserId(asker), TIMER_FLAG_NO_MAPCHANGE);

    if (printChat)
    {
        WM_CPrintToChatAll("%t", "Replaced", spectator, asker);
    }
}

public Action Timer_PromptReconnectingPlayer(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client <= 0 || client > MaxClients)
        return Plugin_Stop;

    g_bReclaimPromptPending[client] = false;

    if (!IsClientInGame(client) || !g_bIsMatchLive || IsOneVsOneMatch())
        return Plugin_Stop;

    if (GetClientTeam(client) > CS_TEAM_SPECTATOR)
        return Plugin_Stop;

    int discIdx = FindActiveTakenSpotForClient(client);
    if (discIdx == -1)
        return Plugin_Stop;

    int elapsed = GetTime() - g_DiscPlayers[discIdx].disconnectTime;
    int maxTime = g_cvReconnectTime.IntValue;
    int remaining = maxTime - elapsed;
    int menuTime = (remaining < 20) ? remaining : 20;
    if (menuTime < 5) menuTime = 5;

    ShowReclaimPanel(client, discIdx, menuTime);
    return Plugin_Stop;
}

public Action Timer_InformReconnectExpired(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client))
    {
        if (TranslationPhraseExists("Reconnect expired"))
            WM_CPrintToChat(client, "%t", "Reconnect expired");
        else
            WM_CPrintToChat(client, "{white}Your reconnect window to reclaim your spot has expired.");
    }
    return Plugin_Stop;
}

void ShowReclaimPanel(int client, int discIdx, int timeout)
{
    Panel panel = new Panel();
    char buffer[128];

    if (g_DiscPlayers[discIdx].replaced)
    {
        int replacer = GetClientOfUserId(g_DiscPlayers[discIdx].replacementUserId);
        char replacerName[MAX_NAME_LENGTH];
        if (replacer > 0 && IsClientInGame(replacer))
        {
            GetClientName(replacer, replacerName, sizeof(replacerName));
        }
        else
        {
            strcopy(replacerName, sizeof(replacerName), "Replacement");
        }

        if (TranslationPhraseExists("Reclaim Spot From Prompt"))
            Format(buffer, sizeof(buffer), "%T", "Reclaim Spot From Prompt", client, replacerName);
        else
            Format(buffer, sizeof(buffer), "Do you want to reclaim your spot from %s?", replacerName);
    }
    else
    {
        if (TranslationPhraseExists("Reclaim Spot Prompt"))
            Format(buffer, sizeof(buffer), "%T", "Reclaim Spot Prompt", client);
        else
            Format(buffer, sizeof(buffer), "Do you want to return to your spot in the match?");
    }

    panel.SetTitle(buffer);
    panel.DrawText(" ");
    panel.DrawText("-----------------------------");

    if (TranslationPhraseExists("Yes Return"))
        Format(buffer, sizeof(buffer), "%T", "Yes Return", client);
    else
        Format(buffer, sizeof(buffer), "Yes, return to my spot");
    panel.DrawItem(buffer);

    if (TranslationPhraseExists("No Stay Spec"))
        Format(buffer, sizeof(buffer), "%T", "No Stay Spec", client);
    else
        Format(buffer, sizeof(buffer), "No, stay in spectators");
    panel.DrawItem(buffer);

    panel.DrawText("-----------------------------");
    panel.DrawText(" ");

    bool sent = panel.Send(client, Handler_ReclaimPanel, timeout);
    delete panel;

    g_bInReclaimPrompt[client] = sent;
}

public int Handler_ReclaimPanel(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        g_bInReclaimPrompt[param1] = false;

        if (param2 == 1) // Yes, return
        {
            if (!g_bIsMatchLive)
            {
                WM_CPrintToChat(param1, "%t", "Match not live");
                return 0;
            }

            char auth[64];
            GetClientAuthId(param1, AuthId_Steam2, auth, sizeof(auth));

            int discIdx = -1;
            for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
            {
                if (g_DiscPlayers[i].active && StrEqual(g_DiscPlayers[i].auth, auth, false))
                {
                    discIdx = i;
                    break;
                }
            }

            if (discIdx == -1)
            {
                if (TranslationPhraseExists("Reconnect expired"))
                    WM_CPrintToChat(param1, "%t", "Reconnect expired");
                else
                    WM_CPrintToChat(param1, "{white}Your reconnect window to reclaim your spot has expired.");
                return 0;
            }

            int elapsed = GetTime() - g_DiscPlayers[discIdx].disconnectTime;
            if (elapsed > g_cvReconnectTime.IntValue)
            {
                g_DiscPlayers[discIdx].active = false;
                if (TranslationPhraseExists("Reconnect expired"))
                    WM_CPrintToChat(param1, "%t", "Reconnect expired");
                else
                    WM_CPrintToChat(param1, "{white}Your reconnect window to reclaim your spot has expired.");
                return 0;
            }

            int team = g_DiscPlayers[discIdx].team;

            if (g_DiscPlayers[discIdx].replaced)
            {
                int replacer = GetClientOfUserId(g_DiscPlayers[discIdx].replacementUserId);
                if (replacer > 0 && IsClientInGame(replacer) && GetClientTeam(replacer) == team)
                {
                    g_DiscPlayers[discIdx].active = false;
                    ReplacePlayers(replacer, param1, false);
                    if (TranslationPhraseExists("Reclaimed spot from replacement"))
                        WM_CPrintToChatAll("%t", "Reclaimed spot from replacement", param1, replacer);
                    else
                        WM_CPrintToChatAll("{lightgreen}%N{white} has reconnected and reclaimed his spot from {lightgreen}%N{white}!", param1, replacer);
                    return 0;
                }
            }

            int playerClass = g_DiscPlayers[discIdx].playerClass;
            if (playerClass <= 0 || playerClass > 4) playerClass = 1;

            if (HasEntProp(param1, Prop_Send, "m_iClass"))
            {
                SetEntProp(param1, Prop_Send, "m_iClass", playerClass);
            }
            if (HasEntProp(param1, Prop_Send, "m_iJoiningState"))
            {
                SetEntProp(param1, Prop_Send, "m_iJoiningState", 0);
            }

            SuppressHelperClassMenu(param1);
            CS_SwitchTeam(param1, team);

            if (HasEntProp(param1, Prop_Send, "m_iClass"))
            {
                SetEntProp(param1, Prop_Send, "m_iClass", playerClass);
            }
            if (HasEntProp(param1, Prop_Send, "m_iJoiningState"))
            {
                SetEntProp(param1, Prop_Send, "m_iJoiningState", 0);
            }
            if (HasEntProp(param1, Prop_Data, "m_iFrags"))
            {
                SetEntProp(param1, Prop_Data, "m_iFrags", g_DiscPlayers[discIdx].frags);
            }
            if (HasEntProp(param1, Prop_Data, "m_iDeaths"))
            {
                SetEntProp(param1, Prop_Data, "m_iDeaths", g_DiscPlayers[discIdx].deaths);
            }

            int playerManager = FindEntityByClassname(-1, "cs_player_manager");
            if (playerManager != -1 && IsValidEntity(playerManager))
            {
                if (HasEntProp(playerManager, Prop_Send, "m_iFrags"))
                {
                    SetEntProp(playerManager, Prop_Send, "m_iFrags", g_DiscPlayers[discIdx].frags, _, param1);
                }
                else if (HasEntProp(playerManager, Prop_Send, "m_iKills"))
                {
                    SetEntProp(playerManager, Prop_Send, "m_iKills", g_DiscPlayers[discIdx].frags, _, param1);
                }

                if (HasEntProp(playerManager, Prop_Send, "m_iDeaths"))
                {
                    SetEntProp(playerManager, Prop_Send, "m_iDeaths", g_DiscPlayers[discIdx].deaths, _, param1);
                }
            }
            if (HasEntProp(param1, Prop_Send, "m_iAccount"))
            {
                SetEntProp(param1, Prop_Send, "m_iAccount", g_DiscPlayers[discIdx].money);
            }

            SetupDeadSpectator(param1, team);

            CloseClientVGUIPanels(param1);
            RequestFrame(Frame_CloseClientPanels, GetClientUserId(param1));
            CreateTimer(0.1, Timer_CloseClientPanels, GetClientUserId(param1), TIMER_FLAG_NO_MAPCHANGE);
            CreateTimer(0.3, Timer_CloseClientPanels, GetClientUserId(param1), TIMER_FLAG_NO_MAPCHANGE);

            if (TranslationPhraseExists("Reclaimed spot"))
                WM_CPrintToChatAll("%t", "Reclaimed spot", param1);
            else
                WM_CPrintToChatAll("{lightgreen}%N{white} has reconnected and reclaimed his spot!", param1);
            g_DiscPlayers[discIdx].active = false;
        }
        else if (param2 == 2)
        {
            char auth[64];
            GetClientAuthId(param1, AuthId_Steam2, auth, sizeof(auth));

            for (int i = 0; i < MAX_DISCONNECTED_ENTRIES; i++)
            {
                if (g_DiscPlayers[i].active && StrEqual(g_DiscPlayers[i].auth, auth, false))
                {
                    g_DiscPlayers[i].active = false;
                    break;
                }
            }

            if (TranslationPhraseExists("Declined return"))
                WM_CPrintToChat(param1, "%t", "Declined return");
            else
                WM_CPrintToChat(param1, "{white}You chose not to return to the match.");
        }
    }
    else if (action == MenuAction_Cancel)
    {
        if (param1 > 0 && param1 <= MaxClients)
        {
            g_bInReclaimPrompt[param1] = false;
        }
    }
    return 0;
}

public void Frame_CleanAskerRagdoll(any data)
{
    int client = GetClientOfUserId(view_as<int>(data));
    if (client > 0 && client <= MaxClients && IsClientInGame(client))
    {
        if (HasEntProp(client, Prop_Send, "m_hRagdoll"))
        {
            int ragdoll = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
            if (ragdoll > MaxClients && IsValidEntity(ragdoll))
            {
                AcceptEntityInput(ragdoll, "Kill");
            }
            SetEntPropEnt(client, Prop_Send, "m_hRagdoll", -1);
        }
    }
}

public void Frame_SetupAskerSpectate(DataPack dp)
{
    dp.Reset();
    int asker = GetClientOfUserId(dp.ReadCell());
    int spectator = GetClientOfUserId(dp.ReadCell());
    delete dp;

    if (asker > 0 && IsClientInGame(asker))
    {
        if (spectator > 0 && IsClientInGame(spectator) && IsPlayerAlive(spectator))
        {
            float origin[3], angles[3];
            GetClientAbsOrigin(spectator, origin);
            GetClientEyeAngles(spectator, angles);
            TeleportEntity(asker, origin, angles, NULL_VECTOR);

            if (HasEntProp(asker, Prop_Send, "m_iObserverMode"))
            {
                SetEntProp(asker, Prop_Send, "m_iObserverMode", 4);
            }
            if (HasEntProp(asker, Prop_Send, "m_hObserverTarget"))
            {
                SetEntPropEnt(asker, Prop_Send, "m_hObserverTarget", spectator);
            }
            FakeClientCommand(asker, "spec_mode 1");
            FakeClientCommand(asker, "spec_player %d", spectator);
        }

        CloseClientVGUIPanels(asker);
    }
}

void CloseClientVGUIPanels(int client)
{
    if (client <= 0 || !IsClientInGame(client))
    {
        return;
    }

    KeyValues kvClose = new KeyValues("data");
    ShowVGUIPanel(client, "team", kvClose, false);
    ShowVGUIPanel(client, "class_ter", kvClose, false);
    ShowVGUIPanel(client, "class_ct", kvClose, false);
    ShowVGUIPanel(client, "specmenu", kvClose, false);
    ShowVGUIPanel(client, "overview", kvClose, false);
    if (IsPlayerAlive(client))
    {
        ShowVGUIPanel(client, "specgui", kvClose, false);
        ClientCommand(client, "cancelselect");
    }
    else
    {
        ShowVGUIPanel(client, "specgui", kvClose, true);
        ClientCommand(client, "cancelselect");
    }
    delete kvClose;
}

public void Frame_CloseClientPanels(any data)
{
    int client = GetClientOfUserId(view_as<int>(data));
    if (client > 0 && IsClientInGame(client))
    {
        if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
        {
            SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
        }
        CloseClientVGUIPanels(client);
    }
}

public Action Timer_CloseClientPanels(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0 && IsClientInGame(client))
    {
        if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
        {
            SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
        }
        CloseClientVGUIPanels(client);
    }
    return Plugin_Stop;
}

void SetupDeadSpectator(int client, int team)
{
    if (client <= 0 || !IsClientInGame(client))
    {
        return;
    }

    if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
    {
        SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
    }

    int target = -1;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i) && IsPlayerAlive(i) && GetClientTeam(i) == team)
        {
            target = i;
            break;
        }
    }

    if (target != -1)
    {
        if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
        {
            SetEntProp(client, Prop_Send, "m_iObserverMode", 4);
        }
        if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
        {
            SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", target);
        }
        FakeClientCommand(client, "spec_mode 1");
        FakeClientCommand(client, "spec_player %d", target);
    }
}

stock void WM_CPrintToChat(int client, const char[] format, any ...)
{
    if (client > 0 && IsClientInGame(client))
    {
        char buffer[512];
        SetGlobalTransTarget(client);
        VFormat(buffer, sizeof(buffer), format, 3);
        CPrintToChat(client, "%s %s", PREFIX, buffer);
    }
}

stock void WM_CPrintToChatAll(const char[] format, any ...)
{
    char buffer[512];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            SetGlobalTransTarget(i);
            VFormat(buffer, sizeof(buffer), format, 2);
            CPrintToChat(i, "%s %s", PREFIX, buffer);
        }
    }
}
