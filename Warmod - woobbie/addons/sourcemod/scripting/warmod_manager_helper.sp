#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>

#pragma newdecls required

#define PLUGIN_VERSION "1.3.5"

/* Chat prefix */

#define PREFIX "{lightgreen}[{default}LN{lightgreen}]"

#define JOINSTATE_PICKING_CLASS 2

public Plugin myinfo =
{
	name        = "WarMod Manager - Helper",
	author      = "Woobbie",
	description = "",
	version     = PLUGIN_VERSION,
	url         = "https://github.com/Woobb1e"
};

// CVars & State

ConVar  g_cvEnable;
ConVar  g_cvStatus;
ConVar  g_cvTeamTarget;

bool    g_bLive;
bool    g_bMatchLive;
bool    g_bWaitingForClass[MAXPLAYERS + 1];
bool    g_bSwapSeen;

Handle  g_fOnHalftimeSwap;

// Plugin Lifecycle

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	CreateNative("Warmod_ShowClassMenu", Native_ShowClassMenu);
	g_fOnHalftimeSwap = CreateGlobalForward("Warmod_Helper_OnHalftimeSwap", ET_Ignore);
	RegPluginLibrary("warmod_manager_helper");
	return APLRes_Success;
}

public void OnPluginStart()
{
	LoadTranslations("warmod_manager/helper");
	g_cvEnable = CreateConVar("wm_helper_enable", "1", "Enable/disable WarMod Manager Helper", 0, true, 0.0, true, 1.0);

	g_cvStatus     = FindConVar("wm_status");
	g_cvTeamTarget = CreateConVar("wm_team_target", "1", "Helper authority: full match team lock - blocks team changes during live rounds and breaks (incl. spectator/auto-assign), opens the class menu on re-select during breaks/warmup (1 = on, 0 = free switching)", 0, true, 0.0, true, 1.0);
	HookEvent("player_spawn", Event_PlayerSpawn, EventHookMode_Post);
	HookEvent("player_team",  Event_PlayerTeam,  EventHookMode_Post);

	AddCommandListener(Listener_JoinTeam,  "jointeam");
	AddCommandListener(Listener_JoinClass, "joinclass");
}

public void OnAllPluginsLoaded()
{
	if (g_cvStatus == null)     g_cvStatus     = FindConVar("wm_status");
	if (g_cvTeamTarget == null) g_cvTeamTarget = FindConVar("wm_team_target");
}

public void OnMapStart()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	g_bSwapSeen = false;
}

public void OnClientDisconnect(int client)
{
	if (client > 0 && client <= MaxClients)
	{
		g_bWaitingForClass[client] = false;
	}
}

// WarMod Core Forwards

public void OnHalfTime()
{
	g_bLive = false;
	g_bMatchLive = true;

	Call_StartForward(g_fOnHalftimeSwap);
	Call_Finish();
}

public void Warmod_OnHalfSwap()
{
	g_bSwapSeen = true;
	g_bLive = false;
	g_bMatchLive = true;

	// delay so the engine finishes team reassignment before we read GetClientTeam()
	CreateTimer(0.1, Timer_ExecuteSwapMenus, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_ExecuteSwapMenus(Handle timer)
{
	if (!HelperEnabled() || g_bLive)
	{
		return Plugin_Stop;
	}

	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			if (IsPlayerAlive(i))
			{
				ForcePlayerSuicide(i);
			}

			if (HasEntProp(i, Prop_Send, "m_iClass"))
			{
				SetEntProp(i, Prop_Send, "m_iClass", 0);
			}
			if (HasEntProp(i, Prop_Send, "m_iJoiningState"))
			{
				SetEntProp(i, Prop_Send, "m_iJoiningState", JOINSTATE_PICKING_CLASS);
			}

			g_bWaitingForClass[i] = true;

			DisplayClassMenuSafe(i);
		}
	}
	return Plugin_Stop;
}

public void OnLiveOn3()
{
	g_bLive = true;
	g_bMatchLive = true;
	ClearAllWaiting();
	g_bSwapSeen = false;
}

public void OnEndMatch()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	g_bSwapSeen = false;
}

public void Warmod_OnLiveStarting()
{
	g_bLive = true;
	g_bMatchLive = true;
	ClearAllWaiting();
	g_bSwapSeen = false;
}

public void Warmod_OnWarmup()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	g_bSwapSeen = false;
}

public void OnResetHalf()
{
	g_bLive = false;
	ClearAllWaiting();
	g_bSwapSeen = false;
}

public void OnResetMatch()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	g_bSwapSeen = false;
}

public void Warmod_OnMatchCancelled()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	g_bSwapSeen = false;
}

// State Helpers

bool HelperEnabled()
{
	return g_cvEnable.BoolValue;
}

bool TeamTargetEnabled()
{
	return (g_cvTeamTarget == null) || g_cvTeamTarget.BoolValue;
}

void ClearAllWaiting()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		g_bWaitingForClass[i] = false;
	}
}

// Events

public void Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
	if (!HelperEnabled() || g_bLive)
	{
		return;
	}

	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	int old_team = event.GetInt("oldteam");
	int new_team = event.GetInt("team");

	if (old_team == new_team)
	{
		return;
	}

	if (new_team > 1)
	{
		if (IsPlayerAlive(client) && !g_bWaitingForClass[client])
		{
			return;
		}

		g_bWaitingForClass[client] = true;

		if (HasEntProp(client, Prop_Send, "m_iClass"))
		{
			SetEntProp(client, Prop_Send, "m_iClass", 0);
		}
		if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
		{
			SetEntProp(client, Prop_Send, "m_iJoiningState", JOINSTATE_PICKING_CLASS);
		}

		if (IsPlayerAlive(client))
		{
			ForcePlayerSuicide(client);
		}

		DisplayClassMenuSafe(client);
	}
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
	if (!HelperEnabled() || g_bLive)
	{
		return;
	}

	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	if (g_bWaitingForClass[client])
	{
		ForcePlayerSuicide(client);
		DisplayClassMenuSafe(client);
	}
}

// Command Listeners

public Action Listener_JoinTeam(int client, const char[] command, int argc)
{
	if (!HelperEnabled() || !TeamTargetEnabled()
		|| client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return Plugin_Continue;
	}

	int current_team = GetClientTeam(client);
	if (current_team <= 1)
	{
		return Plugin_Continue;
	}

	if (argc > 0)
	{
		char arg[16];
		GetCmdArg(1, arg, sizeof(arg));
		int target_team = StringToInt(arg);
		if (target_team == 0)
		{
			if (StrEqual(arg, "t", false) || StrEqual(arg, "terrorist", false) || StrEqual(arg, "2"))
			{
				target_team = CS_TEAM_T;
			}
			else if (StrEqual(arg, "ct", false) || StrEqual(arg, "counter-terrorist", false) || StrEqual(arg, "3"))
			{
				target_team = CS_TEAM_CT;
			}
		}

		if (g_bMatchLive)
		{

			if (target_team != current_team && (target_team == CS_TEAM_T || target_team == CS_TEAM_CT || target_team == 1 || target_team == 0 || target_team == 5))
			{
				WM_CPrintToChat(client, "%t", "Helper_TeamLocked");
				return Plugin_Handled;
			}

			// Re-selecting current team

			if (target_team == current_team)
			{
				if (!g_bLive)
				{
					DisplayClassMenuSafe(client);
				}
				return Plugin_Handled;
			}
		}
		else
		{
			if (target_team == current_team)
			{
				DisplayClassMenuSafe(client);
				return Plugin_Handled;
			}
		}
	}

	return Plugin_Continue;
}

public Action Listener_JoinClass(int client, const char[] command, int argc)
{
	if (!HelperEnabled() || client <= 0 || client > MaxClients || !IsClientInGame(client))
	{
		return Plugin_Continue;
	}

	// Player has chosen a class - they are no longer waiting

	if (g_bWaitingForClass[client])
	{
		g_bWaitingForClass[client] = false;
	}

	if (!g_bLive && GetClientTeam(client) > 1 && !IsPlayerAlive(client))
	{
		CreateTimer(0.2, Timer_RespawnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
		CreateTimer(0.8, Timer_RespawnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
	}
	return Plugin_Continue;
}

public Action Timer_RespawnClassChosen(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);

	if (client <= 0 || !IsClientInGame(client) || g_bLive || GetClientTeam(client) <= 1 || IsPlayerAlive(client))
	{
		return Plugin_Stop;
	}

	if (HasEntProp(client, Prop_Send, "m_iClass") && GetEntProp(client, Prop_Send, "m_iClass") == 0)
	{
		return Plugin_Stop;
	}

	CS_RespawnPlayer(client);

	return Plugin_Stop;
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

// Safe Display Engine

void DisplayClassMenuSafe(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	int team = GetClientTeam(client);
	if (team != CS_TEAM_T && team != CS_TEAM_CT)
	{
		return;
	}

	// Reset m_iClass netprop so the engine accepts a new selection

	if (HasEntProp(client, Prop_Send, "m_iClass"))
	{
		SetEntProp(client, Prop_Send, "m_iClass", 0);
	}

	// Set joining state to picking class

	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", JOINSTATE_PICKING_CLASS);
	}

	// Clean KeyValues payload without MOTD parameters

	KeyValues kv = new KeyValues("data");
	if (team == CS_TEAM_T)
	{
		kv.SetString("title", "#CStrike_Join_T");
		ShowVGUIPanel(client, "class_ter", kv, true);
	}
	else
	{
		kv.SetString("title", "#CStrike_Join_CT");
		ShowVGUIPanel(client, "class_ct", kv, true);
	}
	delete kv;

	g_bWaitingForClass[client] = true;
}

public int Native_ShowClassMenu(Handle plugin, int numParams)
{
	int client = GetNativeCell(1);
	if (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client))
	{
		DisplayClassMenuSafe(client);
	}
	return 0;
}
