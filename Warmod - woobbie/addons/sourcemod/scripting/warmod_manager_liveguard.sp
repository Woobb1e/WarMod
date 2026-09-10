// =========================================================================
// WarMod Manager - Live Guard
//
// Halftime AFK enforcement for WarMod (extracted from warmod.sp core).
// Tracks players who have not picked a character at halftime, shows a
// left-side countdown panel, then kicks (or bans) them. Optionally
// re-arms auto-live once the last AFK player is removed.
//
// ConVars:
//   wm_liveguard_enable   (default 1) - master switch
//   wm_liveguard_time     (default 30) - seconds before kick/ban
//   wm_liveguard_ban_time (default 0)  - 0 = kick, >0 = ban minutes
// =========================================================================

#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <cstrike>

#pragma newdecls required

#define PLUGIN_VERSION "1.3.3"

// Provided by warmod.sp (optional - LiveGuard still loads if warmod is missing)
native void Warmod_ForceLive();
native int Warmod_CancelHalfAutoLive();

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
	MarkNativeAsOptional("Warmod_ForceLive");
	MarkNativeAsOptional("Warmod_CancelHalfAutoLive");
	return APLRes_Success;
}

public Plugin myinfo =
{
	name = "WarMod Manager - Live Guard",
	author = "Woobbie",
	description = "Halftime AFK countdown, kick/ban and auto-live handoff for WarMod",
	version = PLUGIN_VERSION,
	url = "https://github.com/Woobb1e"
};

ConVar g_cvEnable;
ConVar g_cvTime;
ConVar g_cvBanTime;
ConVar g_cvHalfAutoLive;

Handle g_hCheckTimer = INVALID_HANDLE;
int g_iTicks[MAXPLAYERS + 1];
int g_iElapsed = 0;
bool g_bKickedThisHalf = false;
bool g_bForceLiveSent = false;

public void OnPluginStart()
{
	LoadTranslations("warmod_manager/liveguard");

	g_cvEnable = CreateConVar("wm_liveguard_enable", "1", "Enable/disable LiveGuard halftime management", FCVAR_NOTIFY, true, 0.0, true, 1.0);
	g_cvTime = CreateConVar("wm_liveguard_time", "30", "Countdown seconds before kick/ban for unpicked players", FCVAR_NOTIFY, true, 5.0, true, 120.0);
	g_cvBanTime = CreateConVar("wm_liveguard_ban_time", "0", "0 = kick only, >0 = ban duration in minutes", FCVAR_NOTIFY, true, 0.0, true, 10080.0);

	// Core cvar - may not exist yet if warmod loads after us (resolved lazily)
	g_cvHalfAutoLive = FindConVar("wm_half_auto_live");
}

public void OnMapStart()
{
	StopCheck();
	ResetState();
}

public void OnClientDisconnect(int client)
{
	if (client > 0 && client <= MaxClients)
	{
		g_iTicks[client] = 0;
	}
}

// -------------------------------------------------------------------------
// WarMod forwards (hooked by name - no declaration needed)
// -------------------------------------------------------------------------

public void OnHalfTime()
{
	ResetState();
	StopCheck();
	if (g_cvEnable.BoolValue)
	{
		g_hCheckTimer = CreateTimer(1.0, Timer_LiveGuardCheck, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	}
}

public void OnLiveOn3()
{
	StopCheck();
	ResetState();
}

public void OnResetMatch()
{
	StopCheck();
	ResetState();
}

public void OnResetHalf()
{
	StopCheck();
	ResetState();
}

public void Warmod_OnMatchCancelled()
{
	StopCheck();
	ResetState();
}

// Countdown beginning = halftime over (stops us before the delayed OnLiveOn3)
public void Warmod_OnLiveStarting()
{
	StopCheck();
	ResetState();
}

public void Warmod_OnWarmup()
{
	StopCheck();
	ResetState();
}

// -------------------------------------------------------------------------
// Core 1s check: left-side countdown panel + kick/ban enforcement
// A player is "waiting" while they are dead AND classless (m_iClass == 0).
// This mirrors the core engine guards in warmod.sp (Swap/ChooseTeam/
// Event_Player_Team strip m_iClass to 0 and suicide), without needing any
// new natives: the moment they pick a model via joinclass the engine sets
// m_iClass 1-4 (or respawns them) and we stop counting.
// -------------------------------------------------------------------------
public Action Timer_LiveGuardCheck(Handle timer)
{
	if (!g_cvEnable.BoolValue)
	{
		g_hCheckTimer = INVALID_HANDLE;
		ResetState();
		return Plugin_Stop;
	}

	g_iElapsed++;

	int limit = g_cvTime.IntValue;
	if (limit < 5)
	{
		limit = 5;
	}
	if (limit > 120)
	{
		limit = 120;
	}

	int waitingCount = 0;

	for (int i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i) || IsFakeClient(i) || IsClientSourceTV(i))
		{
			continue;
		}
		if (GetClientTeam(i) <= 1)
		{
			g_iTicks[i] = 0;
			continue;
		}

		bool waiting = IsWaitingForClass(i);
		if (!waiting)
		{
			g_iTicks[i] = 0;
			continue;
		}

		waitingCount++;
		g_iTicks[i]++;

		int remaining = limit - g_iTicks[i];
		if (remaining <= 0)
		{
			EnforceAction(i);
			g_iTicks[i] = 0;
		}
		else
		{
			SetGlobalTransTarget(i);
			char title[64];
			Format(title, sizeof(title), "%t", "LiveGuard_Panel_Title", remaining);

			Handle panel = CreatePanel();
			SetPanelTitle(panel, title);
			SendPanelToClient(panel, i, Handler_DoNothing, 1);
			CloseHandle(panel);
		}
	}

	if (waitingCount == 0)
	{
		// OnHalfTime now fires 2s AFTER the physical swap completes (players are
		// already dead/classless, menus already open), so a zero-waiter tick can
		// only mean everyone picked. Two ticks of breathing room, then stop.
		if (g_iElapsed > 2)
		{
			// Everyone picked (or left): hand auto-live back to the core exactly
			// once, and only in the post-kick window - never while the core's own
			// 10s character gate (Timer_HalfWaitChosen) may still fire it.
			MaybeForceLive();
			g_hCheckTimer = INVALID_HANDLE;
			return Plugin_Stop;
		}
		return Plugin_Continue;
	}

	// Refresh the post-kick window while anyone is still unpicked.
	g_bForceLiveSent = false;
	return Plugin_Continue;
}

bool IsWaitingForClass(int client)
{
	// Picked players are alive (or carry a class) - never AFK.
	if (IsPlayerAlive(client))
	{
		return false;
	}
	// Dead + classless = still at the character menu. Note: the timer may
	// fire during the swap frame when the edict is briefly invalid -
	// HasEntProp would throw, so re-validate the client first.
	if (!IsClientInGame(client) || IsFakeClient(client))
	{
		return false;
	}
	if (!HasEntProp(client, Prop_Send, "m_iClass"))
	{
		return true;
	}
	if (GetEntProp(client, Prop_Send, "m_iClass") != 0)
	{
		return false;
	}
	return true;
}

void EnforceAction(int client)
{
	char name[MAX_NAME_LENGTH];
	GetClientName(client, name, sizeof(name));

	int banMinutes = g_cvBanTime.IntValue;
	if (banMinutes > 0)
	{
		char banReason[128];
		SetGlobalTransTarget(client);
		Format(banReason, sizeof(banReason), "%t", "LiveGuard_Ban_Reason");
		LogAction(-1, client, "\"liveguard_ban\" (player \"%L\") (minutes \"%d\")", client, banMinutes);
		BanClient(client, banMinutes, BANFLAG_AUTO, banReason, banReason, "LiveGuard");
		PrintToChatAll("%t", "LiveGuard_Ban_Broadcast", name, banMinutes);
	}
	else
	{
		char kickReason[128];
		SetGlobalTransTarget(client);
		Format(kickReason, sizeof(kickReason), "%t", "LiveGuard_Kick_Reason");
		LogAction(-1, client, "\"liveguard_kick\" (player \"%L\")", client);
		KickClient(client, "%s", kickReason);
		PrintToChatAll("%t", "LiveGuard_Kick_Broadcast", name);
	}

	// A removal just happened: cancel any core auto-live armed for the full
	// roster so the second half does not start mid-cleanup, then allow OUR
	// single post-kick ForceLive once the recount hits zero waiters.
	if (LibraryExists("warmod"))
	{
		Warmod_CancelHalfAutoLive();
	}
	g_bKickedThisHalf = true;
	g_bForceLiveSent = false;
}

void MaybeForceLive()
{
	// Only after we kicked/banned this half (never on a clean natural pick -
	// the core's own Timer_HalfWaitChosen owns that path), only once, only
	// after the 10s character-settle window, and only if the server wants
	// halftime auto-live. Otherwise the core falls back to its ready system.
	if (!g_bKickedThisHalf || g_bForceLiveSent)
	{
		return;
	}
	if (g_iElapsed < 10)
	{
		return;
	}
	if (!LibraryExists("warmod"))
	{
		return;
	}
	if (g_cvHalfAutoLive == null)
	{
		g_cvHalfAutoLive = FindConVar("wm_half_auto_live");
	}
	if (g_cvHalfAutoLive == null || !g_cvHalfAutoLive.BoolValue)
	{
		return;
	}
	g_bForceLiveSent = true;
	Warmod_ForceLive();
}

void StopCheck()
{
	if (g_hCheckTimer != INVALID_HANDLE)
	{
		KillTimer(g_hCheckTimer);
		g_hCheckTimer = INVALID_HANDLE;
	}
}

void ResetState()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		g_iTicks[i] = 0;
	}
	g_iElapsed = 0;
	g_bKickedThisHalf = false;
	g_bForceLiveSent = false;
}

public int Handler_DoNothing(Menu menu, MenuAction action, int param1, int param2)
{
	/* Do nothing */
	return 0;
}


