#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <clientmod>
#include <clientmod/multicolors>
#include <warmod>

#undef REQUIRE_PLUGIN
#include <mapchooser>
#define REQUIRE_PLUGIN

#pragma newdecls required

#define PLUGIN_VERSION "4.2"
#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{white}"

#define NUM_VOTE_MAPS 4

ConVar g_cvEndMatchVoteMap;
ConVar g_cvVoteTime;
ConVar g_cvShowInfo;
ConVar g_cvExcludeRecent;

ArrayList g_aRecentMaps;

Menu g_hVoteMenu = null;
char g_sVoteMaps[NUM_VOTE_MAPS][64];
int g_iMapVotes[NUM_VOTE_MAPS];
int g_iDontChangeVotes = 0;
int g_iTotalVoteMaps = 0;
bool g_bHasVoted[MAXPLAYERS + 1];
int g_iClientVote[MAXPLAYERS + 1];
bool g_bVoteInProgress = false;
int g_iVoteTimeRemaining = 0;
Handle g_hVoteTimer = null;
char g_sWinningMap[64];
char g_sNominatedMaps[NUM_VOTE_MAPS][64];
int g_iNominatorUserID[NUM_VOTE_MAPS];
int g_iNumNominations = 0;

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    RegPluginLibrary("warmod_manager_endmapvote");
    CreateNative("Warmod_EndMapVote_StartVote", Native_StartVote);
    CreateNative("Warmod_EndMapVote_IsVoteInProgress", Native_IsVoteInProgress);
    CreateNative("Warmod_EndMapVote_CanStartVote", Native_CanStartVote);

    MarkNativeAsOptional("NominateMap");
    MarkNativeAsOptional("RemoveNominationByMap");
    MarkNativeAsOptional("RemoveNominationByOwner");
    MarkNativeAsOptional("GetExcludeMapList");
    MarkNativeAsOptional("GetNominatedMapList");
    MarkNativeAsOptional("CanMapChooserStartVote");
    MarkNativeAsOptional("InitiateMapChooserVote");
    MarkNativeAsOptional("HasEndOfMapVoteFinished");
    MarkNativeAsOptional("EndOfMapVoteEnabled");

    return APLRes_Success;
}

public int Native_StartVote(Handle plugin, int numParams)
{
    if (g_bVoteInProgress)
    {
        return false;
    }

    StartStandaloneMapVote();
    return true;
}

public int Native_IsVoteInProgress(Handle plugin, int numParams)
{
    return g_bVoteInProgress;
}

public int Native_CanStartVote(Handle plugin, int numParams)
{
    return !g_bVoteInProgress;
}

public Plugin myinfo =
{
    name        = "WarMod Manager - End Map Vote",
    author      = "@kam.mouh x Woobbie",
    description = "End map voting with Nominations",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/kam19m"
};

public void OnPluginStart()
{
    g_cvEndMatchVoteMap = CreateConVar("wm_endmatch_votemap", "1", "Start vote for the next map at the end of a match.", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvVoteTime        = CreateConVar("wm_endmatch_vote_time", "45", "Time in seconds for map vote countdown.", FCVAR_NONE, true, 5.0, true, 90.0);
    g_cvExcludeRecent   = CreateConVar("wm_endmatch_exclude_recent", "3", "Number of recently played maps to exclude from the vote.", FCVAR_NONE, true, 0.0);

    AutoExecConfig(true, "warmod_manager_endmapvote");

    g_aRecentMaps = new ArrayList(ByteCountToCells(64));

    RegConsoleCmd("warmod_nominate", Command_Nominate, "Nominate a map");
    RegConsoleCmd("warmod_nomlist", Command_Nomlist, "View nominated maps");
    RegConsoleCmd("warmod_revote", Command_Revote, "Change your vote");
    RegConsoleCmd("sm_nominate", Command_Nominate, "Nominate a map");
    RegConsoleCmd("sm_nomlist", Command_Nomlist, "View nominated maps");


    AddCommandListener(Command_Say, "say");
    AddCommandListener(Command_Say, "say_team");
    AddCommandListener(Command_RevoteBlock, "sm_revote");

}

public Action Command_RevoteBlock(int client, const char[] command, int argc)
{
    return Plugin_Handled;
}

public void OnAllPluginsLoaded()
{
    g_cvShowInfo = FindConVar("wm_show_info");
}

public void OnClientDisconnect(int client)
{
    g_bHasVoted[client] = false;
    g_iClientVote[client] = -1;
}

public void OnMapStart()
{
    g_bVoteInProgress = false;
    ResetVoteData();
    
    char currentMap[64];
    GetCurrentMap(currentMap, sizeof(currentMap));
    
    int idx = g_aRecentMaps.FindString(currentMap);
    if (idx != -1) g_aRecentMaps.Erase(idx);
    
    g_aRecentMaps.PushString(currentMap);
    
    while (g_aRecentMaps.Length > g_cvExcludeRecent.IntValue)
    {
        g_aRecentMaps.Erase(0);
    }
}

public void OnEndMatch()
{
    if (!g_cvEndMatchVoteMap.BoolValue || g_bVoteInProgress)
    {
        return;
    }

    if (g_cvShowInfo != null)
    {
        g_cvShowInfo.IntValue = 0;
    }

    ServerCommand("mp_chattime 55");

    CreateTimer(4.0, Timer_StartVoting, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_StartVoting(Handle timer)
{
    StartStandaloneMapVote();
    return Plugin_Stop;
}

void StartStandaloneMapVote()
{

    for (int i = 0; i < NUM_VOTE_MAPS; i++)
    {
        g_sVoteMaps[i][0] = '\0';
        g_iMapVotes[i] = 0;
    }
    for (int i = 1; i <= MaxClients; i++)
    {
        g_bHasVoted[i] = false;
        g_iClientVote[i] = -1;
    }
    g_iDontChangeVotes = 0;
    g_iTotalVoteMaps = 0;
    g_sWinningMap[0] = '\0';

    ArrayList rawList = new ArrayList(ByteCountToCells(64));
    LoadMapsFromMapcycle(rawList);

    if (rawList.Length == 0 && g_iNumNominations == 0)
    {
        PrintToServer("[WarMod] End-map vote not started: no valid maps found in mapcycle.txt.");
        CPrintToChatAll("%s No valid maps found in mapcycle.txt!", PREFIX);
        delete rawList;
        return;
    }

    char currentMap[64];
    GetCurrentMap(currentMap, sizeof(currentMap));

    g_iTotalVoteMaps = 0;


    // Sync any nominations from MapChooser if available
    if (GetFeatureStatus(FeatureType_Native, "GetNominatedMapList") == FeatureStatus_Available)
    {
        ArrayList mcNomList = new ArrayList(ByteCountToCells(64));
        GetNominatedMapList(mcNomList);
        for (int m = 0; m < mcNomList.Length && g_iNumNominations < NUM_VOTE_MAPS; m++)
        {
            char mcMap[64];
            mcNomList.GetString(m, mcMap, sizeof(mcMap));
            bool exists = false;
            for (int n = 0; n < g_iNumNominations; n++)
            {
                if (StrEqual(mcMap, g_sNominatedMaps[n], false))
                {
                    exists = true;
                    break;
                }
            }
            if (!exists)
            {
                strcopy(g_sNominatedMaps[g_iNumNominations], sizeof(g_sNominatedMaps[]), mcMap);
                g_iNominatorUserID[g_iNumNominations] = 0;
                g_iNumNominations++;
            }
        }
        delete mcNomList;
    }

    for (int i = 0; i < g_iNumNominations && g_iTotalVoteMaps < NUM_VOTE_MAPS; i++)
    {
        strcopy(g_sVoteMaps[g_iTotalVoteMaps], sizeof(g_sVoteMaps[]), g_sNominatedMaps[i]);
        g_iMapVotes[g_iTotalVoteMaps] = 0;
        g_iTotalVoteMaps++;
    }


    if (g_iNumNominations > 0)
    {
        for (int i = 0; i < rawList.Length; i++)
        {
            int rand = GetRandomInt(i, rawList.Length - 1);
            rawList.SwapAt(i, rand);
        }
    }


    int neededMaps = NUM_VOTE_MAPS - g_iTotalVoteMaps;
    bool canExcludeRecent = (rawList.Length - g_aRecentMaps.Length) >= neededMaps;

    for (int i = 0; i < rawList.Length && g_iTotalVoteMaps < NUM_VOTE_MAPS; i++)
    {
        char mapName[64];
        rawList.GetString(i, mapName, sizeof(mapName));

        if (StrEqual(mapName, currentMap, false))
            continue;

        bool isRecent = false;
        if (canExcludeRecent)
        {
            for (int r = 0; r < g_aRecentMaps.Length; r++)
            {
                char recentMap[64];
                g_aRecentMaps.GetString(r, recentMap, sizeof(recentMap));
                if (StrEqual(mapName, recentMap, false))
                {
                    isRecent = true;
                    break;
                }
            }
        }
        
        if (isRecent) continue;

        bool alreadyIn = false;
        for (int j = 0; j < g_iTotalVoteMaps; j++)
        {
            if (StrEqual(mapName, g_sVoteMaps[j], false))
            {
                alreadyIn = true;
                break;
            }
        }

        if (!alreadyIn)
        {
            strcopy(g_sVoteMaps[g_iTotalVoteMaps], sizeof(g_sVoteMaps[]), mapName);
            g_iMapVotes[g_iTotalVoteMaps] = 0;
            g_iTotalVoteMaps++;
        }
    }

    delete rawList;

    if (g_iTotalVoteMaps == 0)
    {
        PrintToServer("[WarMod] End-map vote not started: no alternate maps are available.");
        CPrintToChatAll("%s No alternate maps available in mapcycle.txt!", PREFIX);
        return;
    }

    if (g_iNumNominations > 0)
    {
        for (int i = 0; i < g_iTotalVoteMaps; i++)
        {
            int rand = GetRandomInt(i, g_iTotalVoteMaps - 1);
            if (rand != i)
            {
                char tempMap[64];
                strcopy(tempMap, sizeof(tempMap), g_sVoteMaps[i]);
                strcopy(g_sVoteMaps[i], sizeof(g_sVoteMaps[]), g_sVoteMaps[rand]);
                strcopy(g_sVoteMaps[rand], sizeof(g_sVoteMaps[]), tempMap);
            }
        }
    }

    g_hVoteMenu = new Menu(Handler_MapVote);
    g_hVoteMenu.SetTitle("Choose the Nextmap:\n-----------------------");

    for (int i = 0; i < g_iTotalVoteMaps; i++)
    {
        char info[8];
        IntToString(i, info, sizeof(info));
        g_hVoteMenu.AddItem(info, g_sVoteMaps[i]);
    }

    g_hVoteMenu.AddItem("dontchange", "Don't Change");

    g_hVoteMenu.ExitButton = false;
    g_bVoteInProgress = true;
    g_iVoteTimeRemaining = g_cvVoteTime.IntValue;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            g_hVoteMenu.Display(i, MENU_TIME_FOREVER);
        }
    }

    CPrintToChatAll("%s {white}Choose the {lightgreen}map {white}you want to play next{red}!", PREFIX);
    PrintToServer("[WarMod] End-map vote started with %d map option(s).", g_iTotalVoteMaps);

    if (g_hVoteTimer != null)
    {
        delete g_hVoteTimer;
        g_hVoteTimer = null;
    }
    g_hVoteTimer = CreateTimer(1.0, Timer_VoteCountdown, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_VoteCountdown(Handle timer)
{
    if (!g_bVoteInProgress)
    {
        g_hVoteTimer = null;
        return Plugin_Stop;
    }

    if (CheckAllPlayersVoted())
    {
        g_hVoteTimer = null;
        FinishMapVote();
        return Plugin_Stop;
    }

    g_iVoteTimeRemaining--;

    if (g_iVoteTimeRemaining <= 0)
    {
        g_hVoteTimer = null;
        FinishMapVote();
        return Plugin_Stop;
    }

    return Plugin_Continue;
}

bool CheckAllPlayersVoted()
{
    if (!g_bVoteInProgress) return false;
    
    int totalPlayers = 0;
    int votedPlayers = 0;
    
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            totalPlayers++;
            if (g_bHasVoted[i])
            {
                votedPlayers++;
            }
        }
    }
    
    if (totalPlayers > 0 && votedPlayers >= totalPlayers)
    {
        return true;
    }
    
    return false;
}

public int Handler_MapVote(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        int client = param1;
        int itemIndex = param2;

        if (g_bVoteInProgress && !g_bHasVoted[client])
        {
            g_bHasVoted[client] = true;

            char info[16];
            char display[64];
            menu.GetItem(itemIndex, info, sizeof(info), _, display, sizeof(display));

            if (StrEqual(info, "dontchange"))
            {
                g_iDontChangeVotes++;
                g_iClientVote[client] = 99;
                CPrintToChatAll("%s Player {green}%N {white}voted for: {lightgreen}Don't Change", PREFIX, client);
            }
            else
            {
                int mapIdx = StringToInt(info);
                if (mapIdx >= 0 && mapIdx < g_iTotalVoteMaps)
                {
                    g_iMapVotes[mapIdx]++;
                    g_iClientVote[client] = mapIdx;
                }

                CPrintToChatAll("%s Player {green}%N {white}voted for: {lightgreen}%s", PREFIX, client, display);
            }

            if (CheckAllPlayersVoted())
            {
                if (g_hVoteTimer != null)
                {
                    delete g_hVoteTimer;
                    g_hVoteTimer = null;
                }
                FinishMapVote();
            }
        }
    }
    else if (action == MenuAction_Cancel)
    {
        int client = param1;

        if (g_bVoteInProgress && client > 0 && IsClientInGame(client) && !g_bHasVoted[client])
        {
            CreateTimer(0.5, Timer_ReopenMenu, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
        }
    }

    return 0;
}

public Action Timer_ReopenMenu(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);

    if (g_bVoteInProgress && client > 0 && IsClientInGame(client) && !g_bHasVoted[client] && g_hVoteMenu != null)
    {
        g_hVoteMenu.Display(client, MENU_TIME_FOREVER);
    }

    return Plugin_Stop;
}

void FinishMapVote()
{
    g_bVoteInProgress = false;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            CancelClientMenu(i);
        }
    }

    int winningIndex = 0;
    int maxVotes = -1;

    for (int i = 0; i < g_iTotalVoteMaps; i++)
    {
        if (g_iMapVotes[i] > maxVotes)
        {
            maxVotes = g_iMapVotes[i];
            winningIndex = i;
        }
    }

    if (g_iDontChangeVotes > maxVotes)
    {
        GetCurrentMap(g_sWinningMap, sizeof(g_sWinningMap));
        PrintToServer("[WarMod] End-map vote result: stay on '%s' (%d vote(s)).", g_sWinningMap, g_iDontChangeVotes);
        CPrintToChatAll("%s {white}Final Decision: {lightgreen}Don't Change {white}({green}%d {white}votes)", PREFIX, g_iDontChangeVotes);
        CPrintToChatAll("%s {white}Restarting current map in {lightgreen}3 {white}seconds...", PREFIX);
    }
    else
    {
        if (maxVotes <= 0 && g_iTotalVoteMaps > 0)
        {
            winningIndex = GetRandomInt(0, g_iTotalVoteMaps - 1);
        }

        if (g_iTotalVoteMaps > 0)
        {
            strcopy(g_sWinningMap, sizeof(g_sWinningMap), g_sVoteMaps[winningIndex]);
        }
        else
        {
            GetCurrentMap(g_sWinningMap, sizeof(g_sWinningMap));
        }

        PrintToServer("[WarMod] End-map vote result: '%s' (%d vote(s)).", g_sWinningMap, (maxVotes > 0 ? maxVotes : 0));
        CPrintToChatAll("%s {white}Final Decision: {lightgreen}%s {white}({green}%d {white}votes)", PREFIX, g_sWinningMap, (maxVotes > 0 ? maxVotes : 0));
        CPrintToChatAll("%s {white}Changing map in {lightgreen}3 {white}seconds...", PREFIX);
    }

    if (g_hVoteMenu != null)
    {
        delete g_hVoteMenu;
        g_hVoteMenu = null;
    }

    CreateTimer(3.0, Timer_ChangeMap, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_ChangeMap(Handle timer)
{
    if (g_sWinningMap[0] != '\0')
    {
        ServerCommand("changelevel \"%s\"", g_sWinningMap);
    }
    return Plugin_Stop;
}

void ResetVoteData()
{
    for (int i = 0; i < NUM_VOTE_MAPS; i++)
    {
        g_sVoteMaps[i][0] = '\0';
        g_iMapVotes[i] = 0;
        

        g_sNominatedMaps[i][0] = '\0';
        g_iNominatorUserID[i] = 0;
    }
    for (int i = 1; i <= MaxClients; i++)
    {
        g_bHasVoted[i] = false;
        g_iClientVote[i] = -1;
    }
    g_iDontChangeVotes = 0;
    g_iTotalVoteMaps = 0;
    g_iNumNominations = 0;
    g_sWinningMap[0] = '\0';
    g_hVoteTimer = null;
}

void LoadMapsFromMapcycle(ArrayList list)
{
    char path[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, path, sizeof(path), "../../mapcycle.txt");

    if (!FileExists(path))
    {
        strcopy(path, sizeof(path), "mapcycle.txt");
    }

    if (!FileExists(path))
    {
        return;
    }

    File file = OpenFile(path, "r");
    if (file == null)
    {
        return;
    }

    char line[64];
    while (!file.EndOfFile() && file.ReadLine(line, sizeof(line)))
    {
        TrimString(line);

        ReplaceString(line, sizeof(line), "\r", "");
        ReplaceString(line, sizeof(line), "\n", "");

        if (line[0] == '\0' || line[0] == '/' || line[0] == ';' || line[0] == '#')
        {
            continue;
        }

        if (IsMapValid(line))
        {
            if (list.FindString(line) == -1)
            {
                list.PushString(line);
            }
        }
    }

    delete file;
}





public Action Command_Say(int client, const char[] command, int argc)
{
    if (client == 0) return Plugin_Continue;

    char text[192];
    GetCmdArgString(text, sizeof(text));
    StripQuotes(text);
    TrimString(text);

    if (StrEqual(text, "nominate", false) || StrEqual(text, "!nominate", false) || StrEqual(text, "/nominate", false))
    {
        Command_Nominate(client, 0);
        return Plugin_Continue;
    }
    else if (StrEqual(text, "nomlist", false) || StrEqual(text, "!nomlist", false) || StrEqual(text, "/nomlist", false))
    {
        Command_Nomlist(client, 0);
        return Plugin_Continue;
    }
    else if (StrEqual(text, "revote", false) || StrEqual(text, "!revote", false) || StrEqual(text, "/revote", false))
    {
        Command_Revote(client, 0);
        return Plugin_Continue;
    }

    return Plugin_Continue;
}

public Action Command_Nominate(int client, int args)
{
    if (client == 0 || g_bVoteInProgress) return Plugin_Handled;

    ArrayList rawList = new ArrayList(ByteCountToCells(64));
    LoadMapsFromMapcycle(rawList);

    if (rawList.Length == 0)
    {
        CPrintToChat(client, "%s No valid maps found.", PREFIX);
        delete rawList;
        return Plugin_Handled;
    }

    char currentMap[64];
    GetCurrentMap(currentMap, sizeof(currentMap));

    Menu nomMenu = new Menu(Handler_Nominate);
    nomMenu.SetTitle("Nominate a Map:");

    for (int i = 0; i < rawList.Length; i++)
    {
        char mapName[64];
        rawList.GetString(i, mapName, sizeof(mapName));

        if (StrEqual(mapName, currentMap, false)) continue;

        bool isRecent = false;
        for (int r = 0; r < g_aRecentMaps.Length; r++)
        {
            char recentMap[64];
            g_aRecentMaps.GetString(r, recentMap, sizeof(recentMap));
            if (StrEqual(mapName, recentMap, false))
            {
                isRecent = true;
                break;
            }
        }

        bool alreadyNominated = false;
        for (int j = 0; j < g_iNumNominations; j++)
        {
            if (StrEqual(mapName, g_sNominatedMaps[j], false))
            {
                alreadyNominated = true;
                break;
            }
        }
        
        if (isRecent)
        {
            char display[128];
            Format(display, sizeof(display), "%s [Recently Played]", mapName);
            nomMenu.AddItem(mapName, display, ITEMDRAW_DISABLED);
        }
        else if (alreadyNominated)
        {
            char display[128];
            Format(display, sizeof(display), "%s [Nominated]", mapName);
            nomMenu.AddItem(mapName, display, ITEMDRAW_DISABLED);
        }
        else
        {
            nomMenu.AddItem(mapName, mapName);
        }
    }
    
    delete rawList;

    if (nomMenu.ItemCount == 0)
    {
        CPrintToChat(client, "%s No available maps to nominate.", PREFIX);
        delete nomMenu;
        return Plugin_Handled;
    }

    nomMenu.Display(client, MENU_TIME_FOREVER);
    return Plugin_Handled;
}

public int Handler_Nominate(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        int client = param1;
        if (g_bVoteInProgress) return 0;

        char mapName[64];
        menu.GetItem(param2, mapName, sizeof(mapName));


        for (int j = 0; j < g_iNumNominations; j++)
        {
            if (StrEqual(mapName, g_sNominatedMaps[j], false))
            {
                CPrintToChat(client, "%s {red}That map was just nominated by someone else!", PREFIX);
                return 0;
            }
        }

        int userId = GetClientUserId(client);
        int existingIndex = -1;
        for (int j = 0; j < g_iNumNominations; j++)
        {
            if (g_iNominatorUserID[j] == userId)
            {
                existingIndex = j;
                break;
            }
        }

        if (existingIndex != -1)
        {

            strcopy(g_sNominatedMaps[existingIndex], sizeof(g_sNominatedMaps[]), mapName);
            CPrintToChatAll("%s Player {green}%N {white}changed their nomination to {lightgreen}%s", PREFIX, client, mapName);

            if (GetFeatureStatus(FeatureType_Native, "NominateMap") == FeatureStatus_Available)
            {
                NominateMap(mapName, true, client);
            }
        }
        else
        {
            if (g_iNumNominations >= NUM_VOTE_MAPS)
            {
                CPrintToChat(client, "%s {red}Nominations are full!", PREFIX);
                return 0;
            }

            g_iNominatorUserID[g_iNumNominations] = userId;
            strcopy(g_sNominatedMaps[g_iNumNominations], sizeof(g_sNominatedMaps[]), mapName);
            g_iNumNominations++;

            CPrintToChatAll("%s Player {green}%N {white}nominated {lightgreen}%s", PREFIX, client, mapName);

            if (GetFeatureStatus(FeatureType_Native, "NominateMap") == FeatureStatus_Available)
            {
                NominateMap(mapName, true, client);
            }
        }
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

public Action Command_Nomlist(int client, int args)
{
    if (client == 0) return Plugin_Handled;

    if (g_iNumNominations == 0)
    {
        CPrintToChat(client, "%s No maps have been nominated yet.", PREFIX);
        return Plugin_Handled;
    }

    Menu nomlistMenu = new Menu(Handler_Nomlist);
    nomlistMenu.SetTitle("Nominated Maps:");

    for (int i = 0; i < g_iNumNominations; i++)
    {
        char display[128];
        int nomClient = GetClientOfUserId(g_iNominatorUserID[i]);
        if (nomClient > 0 && IsClientInGame(nomClient))
        {
            Format(display, sizeof(display), "%s [%N]", g_sNominatedMaps[i], nomClient);
        }
        else
        {
            Format(display, sizeof(display), "%s [Disconnected]", g_sNominatedMaps[i]);
        }
        nomlistMenu.AddItem("", display, ITEMDRAW_DISABLED);
    }

    nomlistMenu.ExitButton = true;
    nomlistMenu.Display(client, MENU_TIME_FOREVER);

    return Plugin_Handled;
}

public int Handler_Nomlist(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

public Action Command_Revote(int client, int args)
{
    if (client == 0) return Plugin_Handled;

    if (!g_bVoteInProgress)
    {
        return Plugin_Handled;
    }
    
    if (g_bHasVoted[client])
    {
        int prevVote = g_iClientVote[client];
        if (prevVote == 99)
        {
            if (g_iDontChangeVotes > 0) g_iDontChangeVotes--;
        }
        else if (prevVote >= 0 && prevVote < g_iTotalVoteMaps)
        {
            if (g_iMapVotes[prevVote] > 0) g_iMapVotes[prevVote]--;
        }
        
        g_bHasVoted[client] = false;
        g_iClientVote[client] = -1;
        
    }
    
    if (g_hVoteMenu != null)
    {
        g_hVoteMenu.Display(client, MENU_TIME_FOREVER);
    }
    
    return Plugin_Handled;
}
