/**
 * vim: set ts=4 :
 * =============================================================================
 * SourceMod Rock The Vote Plugin
 * Creates a map vote when the required number of players have requested one.
 *
 * SourceMod (C)2004-2008 AlliedModders LLC.  All rights reserved.
 * =============================================================================
 *
 * This program is free software; you can redistribute it and/or modify it under
 * the terms of the GNU General Public License, version 3.0, as published by the
 * Free Software Foundation.
 * 
 * This program is distributed in the hope that it will be useful, but WITHOUT
 * ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS
 * FOR A PARTICULAR PURPOSE.  See the GNU General Public License for more
 * details.
 *
 * You should have received a copy of the GNU General Public License along with
 * this program.  If not, see <http://www.gnu.org/licenses/>.
 *
 * As a special exception, AlliedModders LLC gives you permission to link the
 * code of this program (as well as its derivative works) to "Half-Life 2," the
 * "Source Engine," the "SourcePawn JIT," and any Game MODs that run on software
 * by the Valve Corporation.  You must obey the GNU General Public License in
 * all respects for all other code used.  Additionally, AlliedModders LLC grants
 * this exception to all derivative works.  AlliedModders LLC defines further
 * exceptions, found in LICENSE.txt (as of this writing, version JULY-31-2007),
 * or <http://www.sourcemod.net/license.php>.
 *
 * Version: $Id$
 */

#include <sourcemod>
#include <mapchooser>
#include <nextmap>

#pragma semicolon 1
#pragma newdecls required

native bool Warmod_EndMapVote_StartVote();
native bool Warmod_EndMapVote_IsVoteInProgress();
native bool Warmod_EndMapVote_CanStartVote();

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	MarkNativeAsOptional("Warmod_EndMapVote_StartVote");
	MarkNativeAsOptional("Warmod_EndMapVote_IsVoteInProgress");
	MarkNativeAsOptional("Warmod_EndMapVote_CanStartVote");
	return APLRes_Success;
}

public Plugin myinfo =
{
	name = "LA.NOIRE Rock The Vote",
	author = "AlliedModders LLC, @kam.mouh",
	description = "Provides RTV Map Voting",
	version = SOURCEMOD_VERSION,
	url = "http://www.sourcemod.net/"
};

ConVar g_Cvar_Needed;
ConVar g_Cvar_MinPlayers;
ConVar g_Cvar_InitialDelay;
ConVar g_Cvar_Interval;
ConVar g_Cvar_ChangeTime;
ConVar g_Cvar_RTVPostVoteAction;

bool g_RTVAllowed = false;	// True if RTV is available to players. Used to delay rtv votes.
int g_Voters = 0;				// Total voters connected. Doesn't include fake clients.
int g_Votes = 0;				// Total number of "say rtv" votes
int g_VotesNeeded = 0;			// Necessary votes before map vote begins. (voters * percent_needed)
bool g_Voted[MAXPLAYERS+1] = {false, ...};

bool g_InChange = false;
bool g_bMatchLive = false;
bool g_bInWarmup = true;

public void OnPluginStart()
{
	LoadTranslations("common.phrases");
	LoadTranslations("rockthevote.phrases");
	
	g_Cvar_Needed = CreateConVar("sm_rtv_needed", "0.60", "Percentage of players needed to rockthevote (Def 60%)", 0, true, 0.05, true, 1.0);
	g_Cvar_MinPlayers = CreateConVar("sm_rtv_minplayers", "0", "Number of players required before RTV will be enabled.", 0, true, 0.0, true, float(MAXPLAYERS));
	g_Cvar_InitialDelay = CreateConVar("sm_rtv_initialdelay", "30.0", "Time (in seconds) before first RTV can be held", 0, true, 0.00);
	g_Cvar_Interval = CreateConVar("sm_rtv_interval", "240.0", "Time (in seconds) after a failed RTV before another can be held", 0, true, 0.00);
	g_Cvar_ChangeTime = CreateConVar("sm_rtv_changetime", "0", "When to change the map after a succesful RTV: 0 - Instant, 1 - RoundEnd, 2 - MapEnd", _, true, 0.0, true, 2.0);
	g_Cvar_RTVPostVoteAction = CreateConVar("sm_rtv_postvoteaction", "0", "What to do with RTV's after a mapvote has completed. 0 - Allow, success = instant change, 1 - Deny", _, true, 0.0, true, 1.0);
	
	RegConsoleCmd("sm_rtv", Command_RTV);
	
	AutoExecConfig(true, "rtv");

	OnMapEnd();

	/* Handle late load */
	for (int i=1; i<=MaxClients; i++)
	{
		if (IsClientConnected(i))
		{
			OnClientConnected(i);	
		}	
	}

	ConVar cvStatus = FindConVar("wm_status");
	if (cvStatus != null)
	{
		cvStatus.AddChangeHook(OnWMStatusChanged);
	}
	CheckWarmodStatus();
}

public void OnMapStart()
{
	g_bMatchLive = false;
	g_bInWarmup = true;
	g_InChange = false;
	ResetRTV();
}

public void OnMapEnd()
{
	g_RTVAllowed = false;
	g_Voters = 0;
	g_Votes = 0;
	g_VotesNeeded = 0;
	g_InChange = false;
	g_bMatchLive = false;
	g_bInWarmup = true;
}

public void OnConfigsExecuted()
{
	CheckWarmodStatus();
	CreateTimer(g_Cvar_InitialDelay.FloatValue, Timer_DelayRTV, _, TIMER_FLAG_NO_MAPCHANGE);
}

public void OnClientConnected(int client)
{
	if (!IsFakeClient(client))
	{
		g_Voters++;
		g_VotesNeeded = RoundToCeil(float(g_Voters) * g_Cvar_Needed.FloatValue);
	}
}

public void OnClientDisconnect(int client)
{	
	if (g_Voted[client])
	{
		g_Votes--;
		g_Voted[client] = false;
	}
	
	if (!IsFakeClient(client))
	{
		g_Voters--;
		g_VotesNeeded = RoundToCeil(float(g_Voters) * g_Cvar_Needed.FloatValue);
	}
	
	if (g_Votes && 
		g_Voters && 
		g_Votes >= g_VotesNeeded && 
		g_RTVAllowed &&
		IsWarmup() &&
		!IsMapVoteRunning()) 
	{
		if (g_Cvar_RTVPostVoteAction.IntValue == 1 && HasEndOfMapVoteFinished())
		{
			return;
		}
		
		StartRTV();
	}	
}

public void OnClientSayCommand_Post(int client, const char[] command, const char[] sArgs)
{
	if (!client || IsChatTrigger())
	{
		return;
	}
	
	if (strcmp(sArgs, "rtv", false) == 0 || strcmp(sArgs, "rockthevote", false) == 0)
	{
		if (!IsWarmup())
		{
			return;
		}

		ReplySource old = SetCmdReplySource(SM_REPLY_TO_CHAT);
		
		AttemptRTV(client);
		
		SetCmdReplySource(old);
	}
}

public Action Command_RTV(int client, int args)
{
	if (!client)
	{
		return Plugin_Handled;
	}
	
	if (!IsWarmup())
	{
		return Plugin_Handled;
	}

	AttemptRTV(client);
	
	return Plugin_Handled;
}

bool IsMapVoteRunning()
{
	if (IsVoteInProgress())
	{
		return true;
	}

	if (GetFeatureStatus(FeatureType_Native, "Warmod_EndMapVote_IsVoteInProgress") == FeatureStatus_Available)
	{
		if (Warmod_EndMapVote_IsVoteInProgress())
		{
			return true;
		}
	}
	
	if (GetFeatureStatus(FeatureType_Native, "CanMapChooserStartVote") == FeatureStatus_Available)
	{
		return !CanMapChooserStartVote();
	}
	
	return false;
}

void AttemptRTV(int client)
{
	if (!IsWarmup())
	{
		return;
	}

	if (!g_RTVAllowed || (g_Cvar_RTVPostVoteAction.IntValue == 1 && HasEndOfMapVoteFinished()))
	{
		ReplyToCommand(client, "[SM] %t", "RTV Not Allowed");
		return;
	}
		
	if (IsMapVoteRunning())
	{
		ReplyToCommand(client, "[SM] %t", "RTV Started");
		return;
	}
	
	if (GetClientCount(true) < g_Cvar_MinPlayers.IntValue)
	{
		ReplyToCommand(client, "[SM] %t", "Minimal Players Not Met");
		return;			
	}
	
	if (g_Voted[client])
	{
		ReplyToCommand(client, "[SM] %t", "Already Voted", g_Votes, g_VotesNeeded);
		return;
	}	
	
	char name[MAX_NAME_LENGTH];
	GetClientName(client, name, sizeof(name));
	
	g_Votes++;
	g_Voted[client] = true;
	
	PrintToChatAll("[SM] %t", "RTV Requested", name, g_Votes, g_VotesNeeded);
	
	if (g_Votes >= g_VotesNeeded)
	{
		StartRTV();
	}	
}

public Action Timer_DelayRTV(Handle timer)
{
	if (IsWarmup())
	{
		g_RTVAllowed = true;
	}
	return Plugin_Stop;
}

void StartRTV()
{
	if (g_InChange || !IsWarmup())
	{
		return;	
	}

	// First attempt to start vote via warmod_manager_endmapvote
	if (GetFeatureStatus(FeatureType_Native, "Warmod_EndMapVote_StartVote") == FeatureStatus_Available)
	{
		if (Warmod_EndMapVote_StartVote())
		{
			ResetRTV();
			g_RTVAllowed = false;
			CreateTimer(g_Cvar_Interval.FloatValue, Timer_DelayRTV, _, TIMER_FLAG_NO_MAPCHANGE);
			return;
		}
	}
	
	if (EndOfMapVoteEnabled() && HasEndOfMapVoteFinished())
	{
		/* Change right now then */
		char map[PLATFORM_MAX_PATH];
		if (GetNextMap(map, sizeof(map)))
		{
			GetMapDisplayName(map, map, sizeof(map));
			
			PrintToChatAll("[SM] %t", "Changing Maps", map);
			CreateTimer(5.0, Timer_ChangeMap, _, TIMER_FLAG_NO_MAPCHANGE);
			g_InChange = true;
			
			ResetRTV();
			
			g_RTVAllowed = false;
		}
		return;	
	}
	
	if (CanMapChooserStartVote())
	{
		MapChange when = view_as<MapChange>(g_Cvar_ChangeTime.IntValue);
		InitiateMapChooserVote(when);
		
		ResetRTV();
		
		g_RTVAllowed = false;
		CreateTimer(g_Cvar_Interval.FloatValue, Timer_DelayRTV, _, TIMER_FLAG_NO_MAPCHANGE);
	}
}

void ResetRTV()
{
	g_Votes = 0;
			
	for (int i=1; i<=MAXPLAYERS; i++)
	{
		g_Voted[i] = false;
	}
}

public Action Timer_ChangeMap(Handle hTimer)
{
	g_InChange = false;
	
	if (!IsWarmup())
	{
		return Plugin_Stop;
	}

	LogMessage("RTV changing map manually");
	
	char map[PLATFORM_MAX_PATH];
	if (GetNextMap(map, sizeof(map)))
	{	
		ForceChangeLevel(map, "RTV after mapvote");
	}
	
	return Plugin_Stop;
}

/* WarMod Integration */

bool IsWarmup()
{
	ConVar cvActive = FindConVar("wm_active");
	if (cvActive != null && !cvActive.BoolValue)
	{
		return true;
	}

	ConVar cvStatus = FindConVar("wm_status");
	if (cvStatus != null)
	{
		int status = cvStatus.IntValue;
		if (status == 5 || status == 8 || status >= 11 || status == 6 || status == 7 || status == 9 || status == 10)
		{
			return false;
		}
	}

	ConVar cvCaptainStatus = FindConVar("wm_captain_status");
	if (cvCaptainStatus != null && cvCaptainStatus.IntValue > 0)
	{
		return false;
	}

	return g_bInWarmup && !g_bMatchLive;
}

void CheckWarmodStatus()
{
	ConVar cvActive = FindConVar("wm_active");
	if (cvActive != null && !cvActive.BoolValue)
	{
		g_bMatchLive = false;
		g_bInWarmup = true;
		return;
	}

	ConVar cvStatus = FindConVar("wm_status");
	if (cvStatus != null)
	{
		int status = cvStatus.IntValue;
		if (status == 5 || status == 8 || status >= 11 || status == 6 || status == 7 || status == 9 || status == 10)
		{
			g_bMatchLive = true;
			g_bInWarmup = false;
			ResetRTV();
			g_RTVAllowed = false;
		}
		else if (status == 0 || status == 1 || status == 2)
		{
			g_bMatchLive = false;
			g_bInWarmup = true;
		}
	}
}

public void OnWMStatusChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	int status = StringToInt(newValue);
	if (status == 5 || status == 8 || status >= 11 || status == 6 || status == 7 || status == 9 || status == 10)
	{
		g_bMatchLive = true;
		g_bInWarmup = false;
		ResetRTV();
		g_RTVAllowed = false;
	}
	else if (status == 0 || status == 1 || status == 2)
	{
		g_bMatchLive = false;
		g_bInWarmup = true;
	}
}

public void Warmod_OnLiveStarting()
{
	g_bMatchLive = true;
	g_bInWarmup = false;
	ResetRTV();
	g_RTVAllowed = false;
}

public void OnLiveOn3()
{
	g_bMatchLive = true;
	g_bInWarmup = false;
	ResetRTV();
	g_RTVAllowed = false;
}

public void OnHalfTime()
{
	g_bMatchLive = true;
	g_bInWarmup = false;
	ResetRTV();
	g_RTVAllowed = false;
}

public void OnEndMatch()
{
	g_bMatchLive = false;
	g_bInWarmup = false;
	ResetRTV();
	g_RTVAllowed = false;
}

public void Warmod_OnWarmup()
{
	g_bMatchLive = false;
	g_bInWarmup = true;
	ResetRTV();
	g_RTVAllowed = true;
}

public void Warmod_OnLaunchWarmup()
{
	g_bMatchLive = false;
	g_bInWarmup = true;
	ResetRTV();
	g_RTVAllowed = true;
}

public void OnResetMatch()
{
	g_bMatchLive = false;
	g_bInWarmup = true;
	ResetRTV();
	g_RTVAllowed = true;
}

public void Warmod_OnMatchCancelled()
{
	g_bMatchLive = false;
	g_bInWarmup = true;
	ResetRTV();
	g_RTVAllowed = true;
}
