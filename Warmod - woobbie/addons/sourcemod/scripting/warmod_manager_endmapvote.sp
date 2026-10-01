#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <clientmod>
#include <clientmod/multicolors>
#include <warmod>

#pragma newdecls required

#define PLUGIN_VERSION "2.5.1"
#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{default}"

#define NUM_VOTE_MAPS 4

ConVar g_cvEndMatchVoteMap;
ConVar g_cvVoteTime;
ConVar g_cvShowInfo;

Menu g_hVoteMenu = null;

char g_sVoteMaps[NUM_VOTE_MAPS][64];
int g_iMapVotes[NUM_VOTE_MAPS];
int g_iDontChangeVotes = 0;
int g_iTotalVoteMaps = 0;

bool g_bHasVoted[MAXPLAYERS + 1];
bool g_bVoteInProgress = false;
int g_iVoteTimeRemaining = 0;
Handle g_hVoteTimer = null;

char g_sWinningMap[64];

public Plugin myinfo =
{
    name        = "WarMod Manager - End Map Vote",
    author      = "@kam.mouh x Woobbie",
    description = "",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/kam19m"
};

public void OnPluginStart()
{
    g_cvEndMatchVoteMap = CreateConVar("wm_endmatch_votemap", "1", "Start vote for the next map at the end of a match.", FCVAR_NONE, true, 0.0, true, 1.0);
    g_cvVoteTime        = CreateConVar("wm_endmatch_vote_time", "45", "Time in seconds for map vote countdown.", FCVAR_NONE, true, 5.0, true, 90.0);

    AutoExecConfig(true, "warmod_manager_endmapvote");
}

public void OnAllPluginsLoaded()
{
    g_cvShowInfo = FindConVar("wm_show_info");
}

public void OnMapStart()
{
    g_bVoteInProgress = false;
    ResetVoteData();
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
    ResetVoteData();

    ArrayList rawList = new ArrayList(ByteCountToCells(64));
    LoadMapsFromMapcycle(rawList);

    if (rawList.Length == 0)
    {
        CPrintToChatAll("%s {red}No valid maps found in mapcycle.txt!", PREFIX);
        delete rawList;
        return;
    }

    char currentMap[64];
    GetCurrentMap(currentMap, sizeof(currentMap));

    g_iTotalVoteMaps = 0;

    for (int i = 0; i < rawList.Length; i++)
    {
        int rand = GetRandomInt(i, rawList.Length - 1);
        rawList.SwapAt(i, rand);
    }

    for (int i = 0; i < rawList.Length && g_iTotalVoteMaps < NUM_VOTE_MAPS; i++)
    {
        char mapName[64];
        rawList.GetString(i, mapName, sizeof(mapName));

        if (!StrEqual(mapName, currentMap, false))
        {
            strcopy(g_sVoteMaps[g_iTotalVoteMaps], sizeof(g_sVoteMaps[]), mapName);
            g_iMapVotes[g_iTotalVoteMaps] = 0;
            g_iTotalVoteMaps++;
        }
    }

    delete rawList;

    if (g_iTotalVoteMaps == 0)
    {
        CPrintToChatAll("%s {red}No alternate maps available in mapcycle.txt!", PREFIX);
        return;
    }

    g_hVoteMenu = new Menu(Handler_MapVote);
    g_hVoteMenu.SetTitle("Chose Next Map:\n-----------------------");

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

    CPrintToChatAll("%s {white}Vote for the {lightgreen}Next Map {white}has started!", PREFIX);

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

    g_iVoteTimeRemaining--;

    if (g_iVoteTimeRemaining <= 0)
    {
        g_hVoteTimer = null;
        FinishMapVote();
        return Plugin_Stop;
    }

    return Plugin_Continue;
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
                CPrintToChat(client, "%s {white}You voted for: {lightgreen}Don't Change", PREFIX);
            }
            else
            {
                int mapIdx = StringToInt(info);
                if (mapIdx >= 0 && mapIdx < g_iTotalVoteMaps)
                {
                    g_iMapVotes[mapIdx]++;
                }

                CPrintToChat(client, "%s {white}You voted for: {lightgreen}%s", PREFIX, display);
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
    }
    for (int i = 1; i <= MaxClients; i++)
    {
        g_bHasVoted[i] = false;
    }
    g_iDontChangeVotes = 0;
    g_iTotalVoteMaps = 0;
    g_sWinningMap[0] = '\0';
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
