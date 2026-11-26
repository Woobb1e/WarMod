#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>

#pragma newdecls required

native bool Warmod_IsCaptain(int client);
native void Warmod_SetPlayerSpawnedThisRound(int client, bool spawned);
native bool Warmod_Ask_HasOpenPrompt(int client);
native bool Warmod_IsMatchLive();
native bool Warmod_IsHalfTime();

#define PLUGIN_VERSION "1.6.10"

#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{white}"

#define JOINSTATE_PICKING_CLASS 2

public Plugin myinfo =
{
	name        = "WarMod Manager - Helper",
	author      = "Woobbie, @kam,mouh",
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
ConVar  g_cvGiveSecondary;

bool    g_bLive;
bool    g_bMatchLive;
bool    g_bSpectatorRoutePending[MAXPLAYERS + 1];
bool    g_bWaitingForClass[MAXPLAYERS + 1];
bool    g_bAutoAssignPending[MAXPLAYERS + 1];
bool    g_bClassMenuOpen[MAXPLAYERS + 1];
bool    g_bSkipClassMenuOnce[MAXPLAYERS + 1];
bool    g_bCaptainPhaseLateJoin[MAXPLAYERS + 1];
bool    g_bCaptainSpectatorMovePending[MAXPLAYERS + 1];
bool    g_bLateJoinSpawnBlocked[MAXPLAYERS + 1];
bool    g_bPlayerDiedThisRound[MAXPLAYERS + 1];
bool    g_bPlayerSpawnedThisRound[MAXPLAYERS + 1];
bool    g_bSwapSeen;
float   g_flRoundStartTime;
bool    g_bRoundEnded;
bool    g_bBombPlanted;
bool    g_bHasPlayerEquip;
bool    g_bIsCustomAimMap;
int     g_iPendingClass[MAXPLAYERS + 1];
ConVar  g_cvDebug = null;

Handle  g_fOnHalftimeSwap;

// Plugin Lifecycle
public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	CreateNative("Warmod_ShowClassMenu", Native_ShowClassMenu);
	CreateNative("Warmod_Helper_SuppressClassMenu", Native_SuppressClassMenu);
	MarkNativeAsOptional("Warmod_IsCaptain");
	MarkNativeAsOptional("Warmod_SetPlayerSpawnedThisRound");
	MarkNativeAsOptional("Warmod_Ask_HasOpenPrompt");
	MarkNativeAsOptional("Warmod_IsMatchLive");
	MarkNativeAsOptional("Warmod_IsHalfTime");
	g_fOnHalftimeSwap = CreateGlobalForward("Warmod_Helper_OnHalftimeSwap", ET_Ignore);
	RegPluginLibrary("warmod_manager_helper");
	return APLRes_Success;
}

public void OnPluginStart()
{
	LoadTranslations("warmod_manager/helper");
	LoadTranslations("warmod_manager/captains");
	g_cvEnable = CreateConVar("wm_helper_enable", "1", "Enable/disable WarMod Manager Helper", 0, true, 0.0, true, 1.0);

	g_cvTeamTarget = CreateConVar("wm_team_target", "1", "Helper authority: team lock blocks changes during live matches and captains knife rounds/votes (incl. spectator/auto-assign); opens class menu on re-select during breaks/warmup (1 = on, 0 = free switching)", 0, true, 0.0, true, 1.0);
	g_cvDebug = CreateConVar("wm_helper_debug", "0", "Print helper join/class-menu trace lines to the server console (1 = on, 0 = off)", 0, true, 0.0, true, 1.0);
	g_cvGiveSecondary = CreateConVar("wm_helper_give_secondary", "1", "Give default secondary weapon (USP/Glock) on warmup spawn (1 = enabled with smart map checks, 0 = completely disabled)", 0, true, 0.0, true, 1.0);
	HookEvent("player_spawn", Event_PlayerSpawn, EventHookMode_Post);
	HookEvent("player_team",  Event_PlayerTeam,  EventHookMode_Post);
	HookEvent("player_death", Event_PlayerDeath, EventHookMode_Post);
	HookEvent("round_start", Event_RoundStart);
	HookEvent("round_freeze_end", Event_RoundFreezeEnd);
	HookEvent("round_end", Event_RoundEnd);
	HookEvent("bomb_planted", Event_BombPlanted);
	HookEvent("bomb_defused", Event_BombResolved);
	HookEvent("bomb_exploded", Event_BombResolved);

	AddCommandListener(Listener_JoinGame,  "joingame");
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
	for (int i = 1; i <= MaxClients; i++)
	{
		g_iPendingClass[i] = 0;
		g_bSpectatorRoutePending[i] = false;
		g_bAutoAssignPending[i] = false;
		g_bClassMenuOpen[i] = false;
		g_bSkipClassMenuOnce[i] = false;
		g_bPlayerDiedThisRound[i] = false;
		g_bPlayerSpawnedThisRound[i] = false;
	}
	g_bSwapSeen = false;
	g_flRoundStartTime = 0.0;
	g_bRoundEnded = false;
	g_bBombPlanted = false;

	g_bHasPlayerEquip = (FindEntityByClassname(-1, "game_player_equip") != -1);

	CreateTimer(0.1, Timer_DetectPlayerEquip, _, TIMER_FLAG_NO_MAPCHANGE);

	char mapName[PLATFORM_MAX_PATH];
	GetCurrentMap(mapName, sizeof(mapName));
	for (int i = 0; mapName[i] != '\0'; i++)
	{
		mapName[i] = CharToLower(mapName[i]);
	}

	g_bIsCustomAimMap = (strncmp(mapName, "aim_", 4) == 0
		|| strncmp(mapName, "awp_", 4) == 0
		|| strncmp(mapName, "fy_", 3) == 0);
}

public Action Timer_DetectPlayerEquip(Handle timer)
{
	g_bHasPlayerEquip = (FindEntityByClassname(-1, "game_player_equip") != -1);
	return Plugin_Stop;
}

public void OnClientDisconnect(int client)
{
	if (client > 0 && client <= MaxClients)
	{
		g_bWaitingForClass[client] = false;
		g_bSpectatorRoutePending[client] = false;
		g_bAutoAssignPending[client] = false;
		g_bClassMenuOpen[client] = false;
		g_bSkipClassMenuOnce[client] = false;
		g_bCaptainPhaseLateJoin[client] = false;
		g_bCaptainSpectatorMovePending[client] = false;
		g_bLateJoinSpawnBlocked[client] = false;
		g_bPlayerDiedThisRound[client] = false;
		g_bPlayerSpawnedThisRound[client] = false;
		g_iPendingClass[client] = 0;
	}

	if (g_bMatchLive)
	{
		CreateTimer(0.5, Timer_RecheckDraft, _, TIMER_FLAG_NO_MAPCHANGE);
	}
}

public void OnClientPutInServer(int client)
{
	if (client > 0 && client <= MaxClients)
	{
		g_bWaitingForClass[client] = false;
		g_bSpectatorRoutePending[client] = false;
		g_bAutoAssignPending[client] = false;
		g_bClassMenuOpen[client] = false;
		g_bSkipClassMenuOnce[client] = false;
		g_bCaptainPhaseLateJoin[client] = false;
		g_bCaptainSpectatorMovePending[client] = false;
		g_iPendingClass[client] = 0;
		g_bLateJoinSpawnBlocked[client] = false;
		g_bPlayerDiedThisRound[client] = false;
		g_bPlayerSpawnedThisRound[client] = false;
	}
}

bool IsCaptainSetupActive()
{
	int status = (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : 0;
	return status >= 1 && status <= 7;
}

void MoveCaptainLateJoinToSpectator(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client)
		|| !g_bCaptainPhaseLateJoin[client])
	{
		return;
	}

	bool captainSetupActive = IsCaptainSetupActive();
	g_bCaptainPhaseLateJoin[client] = false;

	if (captainSetupActive && GetClientTeam(client) != CS_TEAM_SPECTATOR)
	{
		ChangeClientTeam(client, CS_TEAM_SPECTATOR);
	}
}

void QueueCaptainLateJoinSpectatorMove(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client)
		|| !g_bCaptainPhaseLateJoin[client] || g_bCaptainSpectatorMovePending[client])
	{
		return;
	}

	g_bCaptainSpectatorMovePending[client] = true;
	RequestFrame(Frame_MoveCaptainLateJoinToSpectator, GetClientUserId(client));
}

public void Frame_MoveCaptainLateJoinToSpectator(any userid)
{
	int client = GetClientOfUserId(userid);
	if (client <= 0 || client > MaxClients)
	{
		return;
	}

	g_bCaptainSpectatorMovePending[client] = false;
	MoveCaptainLateJoinToSpectator(client);
}

public Action Timer_EnforceCaptainLateJoinSpectator(Handle timer, any userid)
{
	QueueCaptainLateJoinSpectatorMove(GetClientOfUserId(userid));
	return Plugin_Stop;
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

int GetRealTeamAliveCount(int team)
{
	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && !IsClientSourceTV(i) && GetClientTeam(i) == team && IsPlayerAlive(i))
		{
			count++;
		}
	}
	return count;
}

int GetUndermannedTeam()
{
	int countT = GetRealTeamCount(CS_TEAM_T);
	int countCT = GetRealTeamCount(CS_TEAM_CT);
	int maxPerTeam = GetMaxPlayersPerTeam();

	if (maxPerTeam > 0)
	{
		if (countT >= maxPerTeam && countCT >= maxPerTeam)
		{
			return 0;
		}
		if (countT < maxPerTeam && countCT >= maxPerTeam)
		{
			return CS_TEAM_T;
		}
		if (countCT < maxPerTeam && countT >= maxPerTeam)
		{
			return CS_TEAM_CT;
		}
	}

	if (countT < countCT)
	{
		return CS_TEAM_T;
	}
	if (countCT < countT)
	{
		return CS_TEAM_CT;
	}

	if (maxPerTeam <= 0 || countT < maxPerTeam)
	{
		return CS_TEAM_T;
	}

	return 0;
}

void CheckAndDraftSpectators()
{
	if (!HelperEnabled() || !g_bMatchLive) return;

	if (g_cvCapStatus != null)
	{
		int capStatus = g_cvCapStatus.IntValue;
		if (capStatus >= 1 && capStatus <= 8) return;
	}

	int neededTeam = GetUndermannedTeam();
	if (neededTeam == 0) return;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && !IsClientSourceTV(i) && GetClientTeam(i) == CS_TEAM_SPECTATOR)
		{
			if (GetFeatureStatus(FeatureType_Native, "Warmod_Ask_HasOpenPrompt") == FeatureStatus_Available && Warmod_Ask_HasOpenPrompt(i))
			{
				continue;
			}

			AssignPlayerToTeamAndOpenClass(i, neededTeam);

			CreateTimer(0.5, Timer_RecheckDraft, _, TIMER_FLAG_NO_MAPCHANGE);
			break;
		}
	}
}

public Action Timer_RecheckDraft(Handle timer)
{
	CheckAndDraftSpectators();
	return Plugin_Stop;
}

void AssignPlayerToTeamAndOpenClass(int client, int team)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	if (g_bAutoAssignPending[client])
	{
		return;
	}

	g_bAutoAssignPending[client] = true;

	if (GetClientTeam(client) != team)
	{
		CS_SwitchTeam(client, team);
	}

	if (HasEntProp(client, Prop_Send, "m_iClass"))
	{
		SetEntProp(client, Prop_Send, "m_iClass", 0);
	}
	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", JOINSTATE_PICKING_CLASS);
	}
	g_bWaitingForClass[client] = true;

	DataPack dp;
	CreateDataTimer(0.1, Timer_PushNativeClassMenu, dp, TIMER_FLAG_NO_MAPCHANGE);
	dp.WriteCell(GetClientUserId(client));
	dp.WriteCell(team);

	CreateTimer(4.0, Timer_DraftClassSelectionTimeout, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

void RespawnLivePlayerWithWeapons(int client)
{
	g_iPendingClass[client] = 0;
	g_bPlayerSpawnedThisRound[client] = true;
	if (GetFeatureStatus(FeatureType_Native, "Warmod_SetPlayerSpawnedThisRound") == FeatureStatus_Available)
	{
		Warmod_SetPlayerSpawnedThisRound(client, true);
	}
	CS_RespawnPlayer(client);
	CreateTimer(0.1, Timer_EnsureDefaultWeapons, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

void HandleLiveClassSelection(int client, int team, int classId)
{
	if (g_flRoundStartTime > 0.0 || g_bRoundEnded || g_bPlayerDiedThisRound[client])
	{
		if (g_flRoundStartTime > 0.0 && !g_bRoundEnded && !g_bPlayerDiedThisRound[client])
		{
			int aliveInTeam = GetRealTeamAliveCount(team);
			int totalInTeam = GetRealTeamCount(team);
			int enemyTeam = (team == CS_TEAM_T) ? CS_TEAM_CT : CS_TEAM_T;
			int aliveInEnemy = GetRealTeamAliveCount(enemyTeam);

			if (aliveInTeam == 0 && (totalInTeam <= 1 || aliveInEnemy <= 1))
			{
				g_iPendingClass[client] = classId;
				CS_TerminateRound(1.0, CSRoundEnd_Draw);
				return;
			}
		}

		g_iPendingClass[client] = classId;
		RequestFrame(Frame_SpectateTeammates, GetClientUserId(client));
		return;
	}

	RespawnLivePlayerWithWeapons(client);
}

public Action Timer_DraftClassSelectionTimeout(Handle timer, any userid)
{
	int client = GetClientOfUserId(view_as<int>(userid));
	if (client <= 0 || !IsClientInGame(client) || IsPlayerAlive(client))
	{
		return Plugin_Stop;
	}

	int team = GetClientTeam(client);
	if (team != CS_TEAM_T && team != CS_TEAM_CT)
	{
		return Plugin_Stop;
	}

	if (g_bWaitingForClass[client] || (HasEntProp(client, Prop_Send, "m_iClass") && GetEntProp(client, Prop_Send, "m_iClass") == 0))
	{
		int classId = GetRandomInt(1, 4);
		SetChosenClassAndFinalize(client, classId);
		g_bWaitingForClass[client] = false;

		int capStatus = (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : 0;
		if (!g_bLive && !g_bMatchLive && capStatus == 0)
		{
			CreateTimer(0.1, Timer_RespawnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
			return Plugin_Stop;
		}

		if (g_bLive || g_bMatchLive)
		{
			HandleLiveClassSelection(client, team, classId);
			return Plugin_Stop;
		}
	}
	return Plugin_Stop;
}

public Action Timer_PushNativeClassMenu(Handle timer, DataPack dp)
{
	dp.Reset();
	int client = GetClientOfUserId(dp.ReadCell());
	int team = dp.ReadCell();

	if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client) || GetClientTeam(client) <= 1
		|| IsPlayerAlive(client)
		|| (HasEntProp(client, Prop_Send, "m_iClass") && GetEntProp(client, Prop_Send, "m_iClass") != 0))
	{
		if (client > 0 && client <= MaxClients)
		{
			g_bAutoAssignPending[client] = false;
			g_bWaitingForClass[client] = false;
		}
		return Plugin_Stop;
	}

	g_bAutoAssignPending[client] = false;
	DisplayClassMenuSafe(client, team);
	return Plugin_Stop;
}


public Action Listener_JoinGame(int client, const char[] command, int argc)
{
	return Plugin_Continue;
}

// WarMod Core Forwards
public void OnHalfTime()
{
	g_bLive = false;
	g_bMatchLive = true;
	ClearLateJoinRespawnState();

	Call_StartForward(g_fOnHalftimeSwap);
	Call_Finish();
}

public void Warmod_OnHalfSwapStarting()
{
	g_bSwapSeen = true;
	ClearLateJoinRespawnState();
}

public void Warmod_OnHalfSwap()
{
	g_bLive = false;
	g_bMatchLive = true;
}

void RemovePlayerRagdoll(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client))
	{
		return;
	}

	if (HasEntProp(client, Prop_Send, "m_hRagdoll"))
	{
		int ragdoll = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
		if (ragdoll > 0 && IsValidEntity(ragdoll))
		{
			AcceptEntityInput(ragdoll, "Kill");
		}
		SetEntPropEnt(client, Prop_Send, "m_hRagdoll", -1);
	}
}

public void OnLiveOn3()
{
	g_bLive = true;
	g_bMatchLive = true;
	g_flRoundStartTime = 0.0;
	g_bRoundEnded = false;
	ClearAllWaiting();
	for (int i = 1; i <= MaxClients; i++)
	{
		g_bCaptainPhaseLateJoin[i] = false;
		g_bPlayerSpawnedThisRound[i] = false;
		g_bLateJoinSpawnBlocked[i] = false;
		g_bPlayerDiedThisRound[i] = false;
	}
	g_bSwapSeen = false;
}

public void OnEndMatch()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	ClearLateJoinRespawnState();
	g_bSwapSeen = false;
}

public void Warmod_OnLiveStarting()
{
	g_bLive = true;
	g_bMatchLive = true;
	g_flRoundStartTime = 0.0;
	g_bRoundEnded = false;
	ClearAllWaiting();
	for (int i = 1; i <= MaxClients; i++)
	{
		g_bCaptainPhaseLateJoin[i] = false;
		g_bPlayerSpawnedThisRound[i] = false;
		g_bLateJoinSpawnBlocked[i] = false;
		g_bPlayerDiedThisRound[i] = false;
	}
	g_bSwapSeen = false;
}

public void Warmod_OnWarmup()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	ClearLateJoinRespawnState();
	g_bSwapSeen = false;
}

public void OnResetHalf()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	ClearLateJoinRespawnState();
	g_bSwapSeen = false;
}

public void OnResetMatch()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	ClearLateJoinRespawnState();
	g_bSwapSeen = false;
}

public void Warmod_OnMatchCancelled()
{
	g_bLive = false;
	g_bMatchLive = false;
	ClearAllWaiting();
	ClearLateJoinRespawnState();
	g_bSwapSeen = false;
}

void ClearLateJoinRespawnState()
{
	g_flRoundStartTime = 0.0;
	g_bRoundEnded = false;

	for (int client = 1; client <= MaxClients; client++)
	{
		g_iPendingClass[client] = 0;
		g_bLateJoinSpawnBlocked[client] = false;
	}
}

// State Helpers
bool HelperEnabled()
{
	return g_cvEnable.BoolValue;
}

bool HelperDebugEnabled()
{
	return (g_cvDebug != null && g_cvDebug.BoolValue);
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
		g_bAutoAssignPending[i] = false;
		g_bClassMenuOpen[i] = false;
		g_bSkipClassMenuOnce[i] = false;
		g_bPlayerDiedThisRound[i] = false;
	}
}

// Events
public void Event_PlayerTeam(Event event, const char[] name, bool dontBroadcast)
{
	int draftClient = GetClientOfUserId(event.GetInt("userid"));
	int draftNewTeam = event.GetInt("team");

	if (HelperEnabled() && draftClient > 0 && draftClient <= MaxClients
		&& g_bCaptainPhaseLateJoin[draftClient] && IsCaptainSetupActive()
		&& draftNewTeam > CS_TEAM_SPECTATOR)
	{
		QueueCaptainLateJoinSpectatorMove(draftClient);
		return;
	}

	if (HelperEnabled() && g_bMatchLive
		&& draftClient > 0 && draftClient <= MaxClients
		&& draftNewTeam <= CS_TEAM_SPECTATOR)
	{
		CreateTimer(0.5, Timer_RecheckDraft, _, TIMER_FLAG_NO_MAPCHANGE);
	}

	if (!HelperEnabled())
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
		if (capStatus == 6 || capStatus == 7)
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

	if (HelperDebugEnabled())
	{
		PrintToServer("[WMHelper DBG] player_team: %N old=%d new=%d helper=%d live=%d match=%d swap=%d cap=%d fight=%d",
			client, old_team, new_team, HelperEnabled() ? 1 : 0, g_bLive ? 1 : 0, g_bMatchLive ? 1 : 0,
			g_bSwapSeen ? 1 : 0, (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : -1,
			(g_cvFight != null && g_cvFight.BoolValue) ? 1 : 0);
	}

	if (old_team == new_team)
	{
		return;
	}

	if (new_team == CS_TEAM_SPECTATOR)
	{
		KeyValues kvSpec = new KeyValues("data");
		ShowVGUIPanel(client, "specgui", kvSpec, true);
		delete kvSpec;
		return;
	}

	if (new_team > 1 && g_bSkipClassMenuOnce[client])
	{
		g_bSkipClassMenuOnce[client] = false;
		g_bWaitingForClass[client] = false;
		g_bClassMenuOpen[client] = false;
		g_bAutoAssignPending[client] = false;
		return;
	}

	if (new_team > 1 && !g_bAutoAssignPending[client])
	{
		g_bWaitingForClass[client] = true;
		g_bClassMenuOpen[client] = false;
		if (HasEntProp(client, Prop_Send, "m_iClass"))
		{
			SetEntProp(client, Prop_Send, "m_iClass", 0);
		}

		RequestFrame(Frame_OpenClassMenuAfterTeamChange, GetClientUserId(client));
	}
}

public void Frame_OpenClassMenuAfterTeamChange(any userid)
{
	int client = GetClientOfUserId(userid);
	if (client <= 0 || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	int team = GetClientTeam(client);
	if (team != CS_TEAM_T && team != CS_TEAM_CT)
	{
		return;
	}

	if ((g_bLive || g_bMatchLive) && IsPlayerAlive(client))
	{
		return;
	}

	if (IsPlayerAlive(client))
	{
		ForcePlayerSuicide(client);
	}

	DisplayClassMenuSafe(client, team);
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast)
{
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client > 0 && client <= MaxClients)
	{
		g_bPlayerDiedThisRound[client] = true;
	}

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
	int client = GetClientOfUserId(event.GetInt("userid"));
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client) || IsClientSourceTV(client))
	{
		return;
	}

	int team = GetClientTeam(client);
	if (team <= 1)
	{
		return;
	}

	g_bPlayerSpawnedThisRound[client] = true;

	RemovePlayerRagdoll(client);
	if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
	{
		SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", -1);
	}
	if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
	{
		SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
	}
	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
	}

	KeyValues kvClose = new KeyValues("data");
	if (IsPlayerAlive(client))
	{
		ShowVGUIPanel(client, "specgui", kvClose, false);
		ShowVGUIPanel(client, "specmenu", kvClose, false);
		ShowVGUIPanel(client, "overview", kvClose, false);
	}
	delete kvClose;

	if (g_bLive || g_bMatchLive)
	{
		return;
	}

	CreateTimer(0.1, Timer_EnsureDefaultWeapons, event.GetInt("userid"), TIMER_FLAG_NO_MAPCHANGE);

	if (!HelperEnabled())
	{
		return;
	}

	if (!IsFakeClient(client) && g_bWaitingForClass[client] && HasEntProp(client, Prop_Send, "m_iClass"))
	{
		if (GetEntProp(client, Prop_Send, "m_iClass") == 0)
		{
			if (!g_bAutoAssignPending[client])
			{
				DisplayClassMenuSafe(client);
			}
		}
		else
		{
			g_bWaitingForClass[client] = false;
			g_bClassMenuOpen[client] = false;
		}
	}
}

stock bool ShouldGiveSecondaryPistol()
{
	if (g_cvGiveSecondary != null && !g_cvGiveSecondary.BoolValue)
	{
		return false;
	}

	if (g_bHasPlayerEquip)
	{
		return false;
	}

	if (g_bIsCustomAimMap)
	{
		return false;
	}

	return true;
}

void EnsureDefaultWeapons(int client)
{
	if (g_cvFight != null && g_cvFight.BoolValue)
	{
		return;
	}

	if (g_cvCapStatus != null)
	{
		int capStatus = g_cvCapStatus.IntValue;
		if ((capStatus >= 1 && capStatus <= 4) || capStatus == 6)
		{
			return;
		}
	}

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

	if (ShouldGiveSecondaryPistol())
	{
		if (GetPlayerWeaponSlot(client, CS_SLOT_SECONDARY) == -1)
		{
			GivePlayerItem(client, (team == CS_TEAM_T) ? "weapon_glock" : "weapon_usp");
		}
	}
}

public Action Timer_EnsureDefaultWeapons(Handle timer, any userid)
{
	int client = GetClientOfUserId(view_as<int>(userid));
	EnsureDefaultWeapons(client);
	return Plugin_Stop;
}

public void Event_RoundStart(Event event, const char[] name, bool dontBroadcast)
{
	g_flRoundStartTime = 0.0;
	g_bRoundEnded = false;
	g_bBombPlanted = false;
	for (int client = 1; client <= MaxClients; client++)
	{
		g_bLateJoinSpawnBlocked[client] = false;
		g_bPlayerDiedThisRound[client] = false;
		g_bPlayerSpawnedThisRound[client] = false;
	}

	CreateTimer(0.15, Timer_RespawnPendingClassPlayers, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action Timer_RespawnPendingClassPlayers(Handle timer)
{
	bool isWarmup = (!g_bLive && !g_bMatchLive && !IsCaptainSetupActive());
	if (g_bRoundEnded || IsCaptainSetupActive() || (!isWarmup && g_flRoundStartTime > 0.0))
	{
		return Plugin_Stop;
	}

	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsClientSourceTV(i))
		{
			bool isBot = IsFakeClient(i);
			if (!isWarmup && isBot)
			{
				continue;
			}

			int team = GetClientTeam(i);
			if (team == CS_TEAM_T || team == CS_TEAM_CT)
			{
				if (isWarmup && !isBot && (g_bWaitingForClass[i] || (HasEntProp(i, Prop_Send, "m_iClass") && GetEntProp(i, Prop_Send, "m_iClass") == 0)))
				{
					continue;
				}

				if (g_iPendingClass[i] > 0)
				{
					SetChosenClassAndFinalize(i, g_iPendingClass[i]);
					g_iPendingClass[i] = 0;
				}

				if (HasEntProp(i, Prop_Send, "m_iClass") && GetEntProp(i, Prop_Send, "m_iClass") == 0)
				{
					SetEntProp(i, Prop_Send, "m_iClass", 1);
				}

				if (!IsPlayerAlive(i))
				{
					RemovePlayerRagdoll(i);
					if (HasEntProp(i, Prop_Send, "m_hObserverTarget"))
					{
						SetEntPropEnt(i, Prop_Send, "m_hObserverTarget", -1);
					}
					if (HasEntProp(i, Prop_Send, "m_iObserverMode"))
					{
						SetEntProp(i, Prop_Send, "m_iObserverMode", 0);
					}
					RespawnLivePlayerWithWeapons(i);
				}
			}
			else
			{
				g_iPendingClass[i] = 0;
			}
		}
	}
	return Plugin_Stop;
}

public void Event_RoundFreezeEnd(Event event, const char[] name, bool dontBroadcast)
{
	g_bRoundEnded = false;
	g_flRoundStartTime = GetGameTime();
}

public void Event_RoundEnd(Event event, const char[] name, bool dontBroadcast)
{
	g_flRoundStartTime = 0.0;
	g_bRoundEnded = true;
	g_bBombPlanted = false;
}

public void Event_BombPlanted(Event event, const char[] name, bool dontBroadcast)
{
	g_bBombPlanted = true;
}

public void Event_BombResolved(Event event, const char[] name, bool dontBroadcast)
{
	g_bBombPlanted = FindEntityByClassname(-1, "planted_c4") != -1;
}

stock bool IsBombPlanted()
{
	if (g_bBombPlanted)
	{
		return true;
	}

	return FindEntityByClassname(-1, "planted_c4") != -1;
}

void SetChosenClassAndFinalize(int client, int classId)
{
	if (HasEntProp(client, Prop_Send, "m_iClass"))
	{
		SetEntProp(client, Prop_Send, "m_iClass", classId);
	}
	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
	}
	g_bWaitingForClass[client] = false;
	g_bClassMenuOpen[client] = false;

	KeyValues kvClose = new KeyValues("data");
	if (IsPlayerAlive(client))
	{
		ShowVGUIPanel(client, "specgui", kvClose, false);
		ShowVGUIPanel(client, "specmenu", kvClose, false);
		ShowVGUIPanel(client, "overview", kvClose, false);
	}
	delete kvClose;
}

public Action Timer_GracePeriodRespawn(Handle timer, any userid)
{
	int client = GetClientOfUserId(view_as<int>(userid));
	if (client > 0 && IsClientInGame(client) && !IsPlayerAlive(client))
	{
		RequestFrame(Frame_SpectateTeammates, userid);
	}
	return Plugin_Stop;
}

void SetClientSpectateTeammates(int client)
{
	if (client <= 0 || !IsClientInGame(client) || IsPlayerAlive(client))
	{
		return;
	}

	int captainStatus = (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : 0;
	if (g_cvFight != null && g_cvFight.BoolValue
		&& captainStatus >= 1 && captainStatus <= 3)
	{
		return;
	}

	int team = GetClientTeam(client);
	int target = -1;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (i != client && IsClientInGame(i) && IsPlayerAlive(i) && GetClientTeam(i) == team)
		{
			target = i;
			break;
		}
	}

	if (target > 0 && IsPlayerAlive(target))
	{
		float origin[3], angles[3];
		GetClientAbsOrigin(target, origin);
		GetClientEyeAngles(target, angles);
		TeleportEntity(client, origin, angles, NULL_VECTOR);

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
		KeyValues kvSpec = new KeyValues("data");
		ShowVGUIPanel(client, "specgui", kvSpec, true);
		delete kvSpec;
	}
}

public void Frame_SpectateTeammates(any data)
{
	int client = GetClientOfUserId(view_as<int>(data));
	if (client > 0 && IsClientInGame(client))
	{
		SetClientSpectateTeammates(client);
	}
}

// Command Listeners
public Action Listener_JoinTeam(int client, const char[] command, int argc)
{
	int capStatus = (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : 0;
	if (capStatus == 1 && StrEqual(command, "jointeam", false)
		&& client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client))
	{
		char captainAutoArg[16];
		if (argc > 0)
		{
			GetCmdArg(1, captainAutoArg, sizeof(captainAutoArg));
		}

		if (argc == 0 || StrEqual(captainAutoArg, "auto", false)
			|| StrEqual(captainAutoArg, "0", false) || StrEqual(captainAutoArg, "5", false))
		{
			g_bCaptainPhaseLateJoin[client] = false;
		}
	}

	bool teamLocked = g_bMatchLive || capStatus == 6 || capStatus == 7;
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
		if (teamLocked && current_team > 1)
		{
			PrintTeamLockedMessage(client, capStatus);
			return Plugin_Stop;
		}
		return Plugin_Continue;
	}

	if (argc == 0)
	{
		return Plugin_Continue;
	}

	char arg[16];
	GetCmdArg(1, arg, sizeof(arg));

	if (StrEqual(arg, "auto", false) || StrEqual(arg, "0") || StrEqual(arg, "5"))
	{
		if (teamLocked && current_team > 1)
		{
			PrintTeamLockedMessage(client, capStatus);
			return Plugin_Stop;
		}

		if (current_team > 1)
		{
			if (!IsPlayerAlive(client) && !teamLocked && capStatus == 0)
			{
				int classId = 1;
				if (HasEntProp(client, Prop_Send, "m_iClass"))
				{
					int curClass = GetEntProp(client, Prop_Send, "m_iClass");
					if (curClass >= 1 && curClass <= 4)
					{
						classId = curClass;
					}
				}
				SetChosenClassAndFinalize(client, classId);
				g_bWaitingForClass[client] = false;
				g_bAutoAssignPending[client] = false;

				if (!g_bLive && !g_bMatchLive)
				{
					CreateTimer(0.1, Timer_RespawnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
					return Plugin_Handled;
				}
				else if (g_flRoundStartTime == 0.0 && !g_bRoundEnded && !g_bPlayerDiedThisRound[client])
				{
					RespawnLivePlayerWithWeapons(client);
					return Plugin_Handled;
				}
			}
			return Plugin_Stop;
		}

		if (current_team <= 1)
		{
			int autoNeeded = GetUndermannedTeam();

			if (autoNeeded != 0)
			{
				if (HelperDebugEnabled())
				{
					PrintToServer("[WMHelper DBG] jointeam auto: %N assigning to undermanned team %d (match=%d)",
						client, autoNeeded, g_bMatchLive ? 1 : 0);
				}

				AssignPlayerToTeamAndOpenClass(client, autoNeeded);
				return Plugin_Handled;
			}

			WM_CPrintToChat(client, "%t", "Helper_TeamFull");
			RouteClientToSpectator(client);
			return Plugin_Handled;
		}

		return Plugin_Continue;
	}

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
		else if (StrEqual(arg, "spec", false) || StrEqual(arg, "spectator", false) || StrEqual(arg, "1"))
		{
			target_team = CS_TEAM_SPECTATOR;
		}
	}

	if (target_team == CS_TEAM_SPECTATOR)
	{
		if (teamLocked && current_team > 1)
		{
			PrintTeamLockedMessage(client, capStatus);
			return Plugin_Stop;
		}
		return Plugin_Continue;
	}

	if (target_team != CS_TEAM_T && target_team != CS_TEAM_CT)
	{
		return Plugin_Continue;
	}

	if (target_team == current_team && IsPlayerAlive(client))
	{
		return Plugin_Stop;
	}

	if (current_team <= 1)
	{
		int neededTeam = GetUndermannedTeam();

		if (neededTeam != 0 && target_team != neededTeam && teamLocked)
		{
			AssignPlayerToTeamAndOpenClass(client, neededTeam);
			return Plugin_Handled;
		}

		if (maxPerTeam > 0 && GetRealTeamCount(target_team) >= maxPerTeam)
		{
			WM_CPrintToChat(client, "%t", "Helper_TeamFull");
			RouteClientToSpectator(client);
			return Plugin_Handled;
		}

		return Plugin_Continue;
	}

	if (teamLocked)
	{
		if (target_team != current_team)
		{
			PrintTeamLockedMessage(client, capStatus);
			return Plugin_Stop;
		}

		if (g_bMatchLive && !g_bLive)
		{
			DisplayClassMenuSafe(client);
		}
		return Plugin_Stop;
	}

	if (target_team == current_team)
	{
		if (!IsPlayerAlive(client) && !teamLocked && capStatus == 0)
		{
			int classId = 1;
			if (HasEntProp(client, Prop_Send, "m_iClass"))
			{
				int curClass = GetEntProp(client, Prop_Send, "m_iClass");
				if (curClass >= 1 && curClass <= 4)
				{
					classId = curClass;
				}
			}
			SetChosenClassAndFinalize(client, classId);
			g_bWaitingForClass[client] = false;
			g_bAutoAssignPending[client] = false;

			if (!g_bLive && !g_bMatchLive)
			{
				CreateTimer(0.1, Timer_RespawnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
				return Plugin_Handled;
			}
			else if (g_flRoundStartTime == 0.0 && !g_bRoundEnded && !g_bPlayerDiedThisRound[client])
			{
				RespawnLivePlayerWithWeapons(client);
				return Plugin_Handled;
			}
		}

		DisplayClassMenuSafe(client);
		return Plugin_Stop;
	}

	if (maxPerTeam > 0 && GetRealTeamCount(target_team) >= maxPerTeam)
	{
		WM_CPrintToChat(client, "%t", "Helper_TeamFull");
		return Plugin_Stop;
	}

	if (target_team != current_team && (target_team == CS_TEAM_T || target_team == CS_TEAM_CT))
	{
		g_bWaitingForClass[client] = true;
		g_bClassMenuOpen[client] = false;
		if (HasEntProp(client, Prop_Send, "m_iClass"))
		{
			SetEntProp(client, Prop_Send, "m_iClass", 0);
		}
	}

	return Plugin_Continue;
}

void RouteClientToSpectator(int client)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	if (GetClientTeam(client) == CS_TEAM_SPECTATOR)
	{
		KeyValues kvSpec = new KeyValues("data");
		ShowVGUIPanel(client, "specgui", kvSpec, true);
		delete kvSpec;
		return;
	}

	g_bSpectatorRoutePending[client] = true;
	ChangeClientTeam(client, CS_TEAM_SPECTATOR);
	g_bSpectatorRoutePending[client] = false;

	KeyValues kvSpec = new KeyValues("data");
	ShowVGUIPanel(client, "specgui", kvSpec, true);
	delete kvSpec;
}

void PrintTeamLockedMessage(int client, int capStatus)
{
	if (capStatus == 6 || capStatus == 7)
	{
		WM_CPrintToChat(client, "%t", "Cannot change team");
		return;
	}

	if (capStatus == 4)
	{
		if (TranslationPhraseExists("Captain Team Locked"))
		{
			CPrintToChat(client, "%s %T", PREFIX, "Captain Team Locked", client);
		}
		else if (TranslationPhraseExists("Cannot change team"))
		{
			CPrintToChat(client, "%s %T", PREFIX, "Cannot change team", client);
		}
		else
		{
			CPrintToChat(client, "%s {white}Team change is locked during the Captains phase!", PREFIX);
		}
		return;
	}

	WM_CPrintToChat(client, "%t", "Helper_TeamLocked");
}

public Action Listener_JoinClass(int client, const char[] command, int argc)
{
	if (!HelperEnabled() || client <= 0 || client > MaxClients || !IsClientInGame(client))
	{
		return Plugin_Continue;
	}

	g_bAutoAssignPending[client] = false;
	g_bClassMenuOpen[client] = false;

	int capStatus = (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : 0;
	if (capStatus >= 1 && capStatus <= 8)
	{
		return Plugin_Continue;
	}

	if (g_cvFight != null && g_cvFight.BoolValue)
	{
		return Plugin_Continue;
	}

	int team = GetClientTeam(client);

	if ((g_bMatchLive || g_bLive) && !IsFakeClient(client) && !IsClientSourceTV(client)
		&& !IsPlayerAlive(client) && (team == CS_TEAM_T || team == CS_TEAM_CT))
	{
		int classId = 1;
		if (argc > 0)
		{
			char classArg[8];
			GetCmdArg(1, classArg, sizeof(classArg));
			classId = StringToInt(classArg);
		}

		if (classId < 1 || classId > 4)
		{
			classId = GetRandomInt(1, 4);
		}

		SetChosenClassAndFinalize(client, classId);
		g_bWaitingForClass[client] = false;

		HandleLiveClassSelection(client, team, classId);
		return Plugin_Handled;
	}

	if (g_bWaitingForClass[client])
	{
		g_bWaitingForClass[client] = false;
	}

	if (HelperDebugEnabled())
	{
		PrintToServer("[WMHelper DBG] joinclass: %N team=%d class=%d live=%d match=%d",
			client, GetClientTeam(client),
			HasEntProp(client, Prop_Send, "m_iClass") ? GetEntProp(client, Prop_Send, "m_iClass") : -1,
			g_bLive ? 1 : 0, g_bMatchLive ? 1 : 0);
	}

	if (!g_bLive && !g_bMatchLive && capStatus == 0 && GetClientTeam(client) > 1)
	{
		if (IsPlayerAlive(client))
		{
			return Plugin_Handled;
		}

		int classId = 1;
		if (argc > 0)
		{
			char classArg[8];
			GetCmdArg(1, classArg, sizeof(classArg));
			classId = StringToInt(classArg);
		}
		if (classId < 1 || classId > 4)
		{
			classId = 1;
		}
		SetChosenClassAndFinalize(client, classId);
		CreateTimer(0.2, Timer_RespawnClassChosen, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
	}
	return Plugin_Continue;
}

public Action Timer_RespawnClassChosen(Handle timer, int userid)
{
	int client = GetClientOfUserId(userid);

	if ((g_bLive || g_bMatchLive)
		&& GetFeatureStatus(FeatureType_Native, "Warmod_IsMatchLive") == FeatureStatus_Available
		&& GetFeatureStatus(FeatureType_Native, "Warmod_IsHalfTime") == FeatureStatus_Available
		&& !Warmod_IsMatchLive() && !Warmod_IsHalfTime())
	{
		g_bLive = false;
		g_bMatchLive = false;
	}

	int capStatus = (g_cvCapStatus != null) ? g_cvCapStatus.IntValue : 0;
	if (client <= 0 || !IsClientInGame(client) || g_bLive || g_bMatchLive || capStatus != 0
		|| GetClientTeam(client) <= 1 || IsPlayerAlive(client))
	{
		return Plugin_Stop;
	}

	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
	}
	if (HasEntProp(client, Prop_Send, "m_iClass") && GetEntProp(client, Prop_Send, "m_iClass") == 0)
	{
		SetEntProp(client, Prop_Send, "m_iClass", 1);
	}

	RemovePlayerRagdoll(client);
	if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
	{
		SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", -1);
	}
	if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
	{
		SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
	}
	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
	}

	KeyValues kvClose = new KeyValues("data");
	ShowVGUIPanel(client, "specgui", kvClose, false);
	ShowVGUIPanel(client, "specmenu", kvClose, false);
	ShowVGUIPanel(client, "overview", kvClose, false);
	delete kvClose;
	CS_RespawnPlayer(client);
	CreateTimer(0.1, Timer_EnsureDefaultWeapons, userid, TIMER_FLAG_NO_MAPCHANGE);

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

void DisplayClassMenuSafe(int client, int forceTeam = 0)
{
	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
	{
		return;
	}

	if (IsPlayerAlive(client))
	{
		return;
	}

	int team = (forceTeam != 0) ? forceTeam : GetClientTeam(client);
	if (team != CS_TEAM_T && team != CS_TEAM_CT)
	{
		return;
	}

	if (HelperDebugEnabled())
	{
		PrintToServer("[WMHelper DBG] DisplayClassMenuSafe: %N team=%d classProp=%d", client, team,
			HasEntProp(client, Prop_Send, "m_iClass") ? GetEntProp(client, Prop_Send, "m_iClass") : -1);
	}

	if (HasEntProp(client, Prop_Send, "m_iClass"))
	{
		SetEntProp(client, Prop_Send, "m_iClass", 0);
	}

	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", JOINSTATE_PICKING_CLASS);
	}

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
	g_bClassMenuOpen[client] = true;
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

public int Native_SuppressClassMenu(Handle plugin, int numParams)
{
	int client = GetNativeCell(1);
	if (client > 0 && client <= MaxClients)
	{
		g_bSkipClassMenuOnce[client] = true;
		g_bWaitingForClass[client] = false;
		g_bClassMenuOpen[client] = false;
		g_bAutoAssignPending[client] = false;
		g_iPendingClass[client] = 0;
	}
	return 0;
}
