#pragma semicolon 1
#include <sourcemod>
#include <clientmod>
#include <clientmod/multicolors>
#include <warmod>

#pragma newdecls required

public Plugin myinfo =
{
    name        = "WarMod Manager - Vote Stop",
    author      = "@kam.mouh",
    description = "Vote to stop the current match",
    version     = "1.0",
    url         = "https://github.com/kam19m"
};

#define PREFIX "{lightgreen}[{default}LN{lightgreen}]"

int g_iVotes;
bool g_bHasVoted[MAXPLAYERS + 1];
bool g_bMatchLive;
ConVar g_cvVoteStopPercentage;

public void OnPluginStart()
{
    g_cvVoteStopPercentage = CreateConVar("wm_votestop_percent", "0.70", "Percentage of players required to stop the match", FCVAR_NONE, true, 0.1, true, 1.0);
    
    RegConsoleCmd("sm_votestop", Command_VoteStop, "Vote to stop the match");
}

public void OnMapStart()
{
    g_bMatchLive = false;
    ResetVotes();
}

public int OnLiveOn3()
{
    g_bMatchLive = true;
    return 0;
}

public int OnEndMatch()
{
    g_bMatchLive = false;
    ResetVotes();
    return 0;
}

public int Warmod_OnWarmup()
{
    g_bMatchLive = false;
    ResetVotes();
    return 0;
}

public void OnClientDisconnect(int client)
{
    if (g_bHasVoted[client])
    {
        g_bHasVoted[client] = false;
        g_iVotes--;
        CheckVotes();
    }
}

public Action Command_VoteStop(int client, int args)
{
    if (client == 0 || !IsClientInGame(client))
    {
        return Plugin_Handled;
    }
    
    if (!g_bMatchLive)
    {
        CPrintToChat(client, "%s {white}You can only {lightgreen}vote {white}to stop when the match is live.", PREFIX);
        return Plugin_Handled;
    }
    
    if (GetClientTeam(client) <= 1)
    {
        CPrintToChat(client, "%s {white}Spectators cannot vote.", PREFIX);
        return Plugin_Handled;
    }
    
    if (g_bHasVoted[client])
    {
        CPrintToChat(client, "%s {white}You have already voted to stop the match.", PREFIX);
        return Plugin_Handled;
    }
    
    g_bHasVoted[client] = true;
    g_iVotes++;
    
    int required = GetRequiredVotes();
    
    CPrintToChatAll("%s {green}%N{white} wants to stop the match! [{green}%d{white}/{green}%d{white} required]", PREFIX, client, g_iVotes, required);
    
    CheckVotes();
    
    return Plugin_Handled;
}

void ResetVotes()
{
    g_iVotes = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        g_bHasVoted[i] = false;
    }
}

int GetRequiredVotes()
{
    int playing = 0;
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
        {
            playing++;
        }
    }
    
    if (playing == 0) return 999;
    
    int required = RoundToCeil(float(playing) * g_cvVoteStopPercentage.FloatValue);
    if (required < 1) required = 1;
    return required;
}

void CheckVotes()
{
    if (g_iVotes > 0 && g_iVotes >= GetRequiredVotes())
    {
        CPrintToChatAll("%s {white}Vote Stop successful! {green}Stopping the match.", PREFIX);
        ServerCommand("cancelmatch");
        ResetVotes();
    }
}
