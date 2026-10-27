#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <sdkhooks>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>

#pragma newdecls required

#define PLUGIN_VERSION "1.4.2"

#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{white}"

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
ConVar  g_cvTeamTarget;
ConVar  g_cvCapStatus;
ConVar  g_cvFight;
ConVar  g_cvMaxPlayers;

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

	g_cvTeamTarget = CreateConVar("wm_team_target", "1", "Helper authority: full match team lock - blocks team changes during live rounds and breaks (incl. spectator/auto-assign), opens the class menu on re-select during breaks/warmup (1 = on, 0 = free switching)", 0, true, 0.0, true, 1.0);
	HookEvent("player_spawn", Event_PlayerSpawn, EventHookMode_Post);
	HookEvent("player_team",  Event_PlayerTeam,  EventHookMode_Post);
	HookEvent("player_death", Event_PlayerDeath, EventHookMode_Post);

	AddCommandListener(Listener_JoinTeam,  "jointeam");
	AddCommandListener(Listener_JoinClass, "joinclass");
	AddCommandListener(Listener_JoinTeam,  "spectate");
}

public void OnAllPluginsLoaded()
{
	if (g_cvTeamTarget == null) g_cvTeamTarget = FindConVar("wm_team_target");
	if (g_cvCapStatus == null)  g_cvCapStatus  = FindConVar("wm_captain_status");
	if (g_cvFight == null)      g_cvFight      = FindConVar("wm_captains_fight_active");
	if (g_cvMaxPlayers == null) g_cvMaxPlayers = FindConVar("wm_max_players");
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

int GetMaxPlayersPerTeam()
{
	int maxTotal = (g_cvMaxPlayers != null) ? g_cvMaxPlayers.IntValue : 10;
	if (maxTotal <= 0)
	{
		return 0;
	}
	int perTeam = maxTotal / 2;
	return (perTeam < 1) ? 1 : perTeam;
}

int GetRealTeamCount(int team)
{
	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && !IsClientSourceTV(i) && GetClientTeam(i) == team)
		{
			count++;
		}
	}
	return count;
}

// WarMod Core Forwards
public void OnHalfTime()
{
	g_bLive = false;
	g_bMatchLive = true;

	Call_StartForward(g_fOnHalftimeSwap);
	Call_Finish();
}

public void Warmod_OnHalfSwapStarting()
{
	g_bSwapSeen = true;
}

public void Warmod_OnHalfSwap()
{
	g_bLive = false;
	g_bMatchLive = true;

	CreateTimer(0.1, Timer_ExecuteSwapMenus, _, TIMER_FLAG_NO_MAPCHANGE);
}

void RemovePlayerRagdoll(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client))
	{
		return;
	}

	int ragdoll = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
	if (ragdoll > 0 && IsValidEntity(ragdoll))
	{
		AcceptEntityInput(ragdoll, "Kill");
	}
}

bool KillPlayerGuaranteed(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client))
	{
		return false;
	}

	if (!IsPlayerAlive(client))
	{
		return true;
	}

	if (HasEntProp(client, Prop_Data, "m_takedamage"))
	{
		SetEntProp(client, Prop_Data, "m_takedamage", 2, 1);
	}
	if (HasEntProp(client, Prop_Send, "m_takedamage"))
	{
		SetEntProp(client, Prop_Send, "m_takedamage", 2);
	}
	SetEntityFlags(client, GetEntityFlags(client) & ~FL_FROZEN);

	ForcePlayerSuicide(client);

	if (IsPlayerAlive(client))
	{
		SDKHooks_TakeDamage(client, 0, 0, 10000.0, DMG_GENERIC);
	}

	if (IsPlayerAlive(client))
	{
		LogError("[WarMod] Failed to kill client %N during team/class transition.", client);
		return false;
	}

	for (int slot = 0; slot <= 4; slot++)
	{
		int weapon;
		while ((weapon = GetPlayerWeaponSlot(client, slot)) != -1)
		{
			if (weapon <= 0 || !IsValidEntity(weapon))
			{
				break;
			}
			RemovePlayerItem(client, weapon);
			AcceptEntityInput(weapon, "Kill");
		}
	}

	RequestFrame(Frame_RemoveRagdollAfterSuicide, GetClientUserId(client));
	return true;
}

public void Frame_RemoveRagdollAfterSuicide(any data)
{
	int client = GetClientOfUserId(view_as<int>(data));
	if (client > 0 && IsClientInGame(client))
	{
		RemovePlayerRagdoll(client);
	}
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
			if (IsPlayerAlive(i) && !KillPlayerGuaranteed(i))
			{
				continue;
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

			CreateTimer(0.1, Timer_DelayedDisplayClassMenu, GetClientUserId(i), TIMER_FLAG_NO_MAPCHANGE);
		}
	}
	return Plugin_Stop;
}

public Action Timer_DelayedDisplayClassMenu(Handle timer, any userid)
{
	int client = GetClientOfUserId(userid);
	if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client) || g_bLive || GetClientTeam(client) <= 1)
	{
		return Plugin_Stop;
	}

	if (IsPlayerAlive(client) && !KillPlayerGuaranteed(client))
	{
		return Plugin_Stop;
	}

	DisplayClassMenuSafe(client);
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
	g_bMatchLive = false;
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

	if (g_bSwapSeen)
	{
		return;
	}

	if (g_cvFight != null && g_cvFight.BoolValue)
	{
		return;
	}

	if (g_cvCapStatus != null)
	{
		int capStatus = g_cvCapStatus.IntValue;
		if (capStatus == 6 || capStatus == 7) // 6 = KNIFE_ROUND, 7 = KNIFE_VOTE
		{
			return;
		}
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
			if (!KillPlayerGuaranteed(client))
			{
				return;
			}
		}

		g_bWaitingForClass[client] = true;

		DataPack pack;
		CreateDataTimer(0.1, Timer_DelayedClassMenu, pack, TIMER_FLAG_NO_MAPCHANGE);
		pack.WriteCell(GetClientUserId(client));
		pack.WriteCell(new_team);
	}
}

public Action Timer_DelayedClassMenu(Handle timer, DataPack pack)
{
	pack.Reset();
	int client = GetClientOfUserId(pack.ReadCell());
	int team   = pack.ReadCell();

	if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client))
	{
		return Plugin_Stop;
	}
	if (!HelperEnabled() || g_bLive || GetClientTeam(client) <= 1)
	{
		return Plugin_Stop;
	}
	if (g_bSwapSeen)
	{
		return Plugin_Stop;
	}

	DisplayClassMenuSafe(client, team);
	return Plugin_Stop;
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
	if (g_bLive || g_bMatchLive)
	{
		return;
	}

	int userid = event.GetInt("userid");
	if (userid > 0)
	{
		RequestFrame(Frame_CleanRagdoll, userid);
	}
}

public void Frame_CleanRagdoll(any data)
{
	if (g_bLive || g_bMatchLive)
	{
		return;
	}

	int client = GetClientOfUserId(view_as<int>(data));
	if (client > 0 && IsClientInGame(client))
	{
		RemovePlayerRagdoll(client);
	}
}

public void Event_PlayerSpawn(Event event, const char[] name, bool dontBroadcast)
{
	if (g_bLive)
	{
		return;
	}

	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client <= 0 || client > MaxClients || !IsClientInGame(client))
	{
		return;
	}

	RequestFrame(Frame_EnsureDefaultWeapons, event.GetInt("userid"));

	if (!HelperEnabled())
	{
		return;
	}

	RemovePlayerRagdoll(client);

	if (!IsFakeClient(client) && g_bWaitingForClass[client])
	{
		ForcePlayerSuicide(client);
		DisplayClassMenuSafe(client);
	}
}

void EnsureDefaultWeapons(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || !IsPlayerAlive(client))
	{
		return;
	}

	int team = GetClientTeam(client);
	if (team != CS_TEAM_T && team != CS_TEAM_CT)
	{
		return;
	}

	if (GetPlayerWeaponSlot(client, CS_SLOT_KNIFE) == -1)
	{
		GivePlayerItem(client, "weapon_knife");
	}

	if (GetPlayerWeaponSlot(client, CS_SLOT_SECONDARY) == -1)
	{
		GivePlayerItem(client, (team == CS_TEAM_T) ? "weapon_glock" : "weapon_usp");
	}
}

public void Frame_EnsureDefaultWeapons(any data)
{
	if (g_bLive)
	{
		return;
	}

	int client = GetClientOfUserId(view_as<int>(data));
	EnsureDefaultWeapons(client);
}

// Command Listeners
public Action Listener_JoinTeam(int client, const char[] command, int argc)
{
	int capStatus = (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : 0;
	if ((capStatus >= 1 && capStatus <= 3) || capStatus == 4)
	{
		return Plugin_Continue;
	}

	if (g_cvFight != null && g_cvFight.BoolValue)
	{
		return Plugin_Continue;
	}

	if (!HelperEnabled() || !TeamTargetEnabled()
		|| client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return Plugin_Continue;
	}

	int current_team = GetClientTeam(client);
	int maxPerTeam = GetMaxPlayersPerTeam();

	if (StrEqual(command, "spectate", false))
	{
		if (g_bMatchLive && current_team > 1)
		{
			WM_CPrintToChat(client, "%t", "Helper_TeamLocked");
			return Plugin_Stop;
		}
		return Plugin_Continue;
	}

	int target_team = current_team;

	if (argc > 0)
	{
		char arg[16];
		GetCmdArg(1, arg, sizeof(arg));
		target_team = StringToInt(arg);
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

		if (StrEqual(arg, "auto", false) || target_team == 0 || target_team == 5)
		{
			return Plugin_Stop;
		}
	}

	if (target_team == 1)
	{
		if (g_bMatchLive && current_team > 1)
		{
			WM_CPrintToChat(client, "%t", "Helper_TeamLocked");
			return Plugin_Stop;
		}
		return Plugin_Continue;
	}

	if (target_team != CS_TEAM_T && target_team != CS_TEAM_CT)
	{
		return Plugin_Continue;
	}

	if (current_team <= 1)
	{
		if (maxPerTeam > 0 && GetRealTeamCount(target_team) >= maxPerTeam)
		{
			WM_CPrintToChat(client, "%t", "Helper_TeamFull");
			return Plugin_Stop;
		}
		return Plugin_Continue;
	}

	if (g_bMatchLive)
	{
		if (target_team != current_team)
		{
			WM_CPrintToChat(client, "%t", "Helper_TeamLocked");
			return Plugin_Stop;
		}

		if (!g_bLive)
		{
			DisplayClassMenuSafe(client);
		}
		return Plugin_Stop;
	}

	if (target_team == current_team)
	{
		DisplayClassMenuSafe(client);
		return Plugin_Stop;
	}

	if (maxPerTeam > 0 && GetRealTeamCount(target_team) >= maxPerTeam)
	{
		WM_CPrintToChat(client, "%t", "Helper_TeamFull");
		return Plugin_Stop;
	}

	return Plugin_Continue;
}

public Action Listener_JoinClass(int client, const char[] command, int argc)
{
	if (!HelperEnabled() || client <= 0 || client > MaxClients || !IsClientInGame(client))
	{
		return Plugin_Continue;
	}

	int capStatus = (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : 0;
	if ((capStatus >= 1 && capStatus <= 3) || capStatus == 4)
	{
		return Plugin_Continue;
	}

	if (g_cvFight != null && g_cvFight.BoolValue)
	{
		return Plugin_Continue;
	}

	if (g_bWaitingForClass[client])
	{
		g_bWaitingForClass[client] = false;
	}

	if (!g_bLive && GetClientTeam(client) > 1 && !IsPlayerAlive(client))
	{
		CreateTimer(0.2, Timer_RespawnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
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

	RemovePlayerRagdoll(client);
	CS_RespawnPlayer(client);
	RequestFrame(Frame_EnsureDefaultWeapons, userid);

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
void DisplayClassMenuSafe(int client, int forceTeam = 0)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	int team = (forceTeam != 0) ? forceTeam : GetClientTeam(client);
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
