#if defined _warmod_included
#endinput
#endif
#define _warmod_included

#define SPECTATOR_TEAM 1
#define TERRORIST_TEAM 2
#define COUNTER_TERRORIST_TEAM 3

#define DEFAULT_CT_NAME "Counter-Terrorists"
#define DEFAULT_T_NAME "Terrorists"

#define PLAYER_DISC -1
#define PLAYER_READY 1
#define PLAYER_UNREADY 2

#define SCORE_CT 0
#define SCORE_T 1

#define SCORE_FIRST_HALF 0
#define SCORE_SECOND_HALF 1

#define DMG_MSG_SIZE 8192

#define NUM_WEAPONS        28
#define LOG_HIT_OFFSET     7

#define LOG_HIT_SHOTS      0
#define LOG_HIT_HITS       1
#define LOG_HIT_KILLS      2
#define LOG_HIT_HEADSHOTS  3
#define LOG_HIT_TEAMKILLS  4
#define LOG_HIT_DAMAGE     5
#define LOG_HIT_DEATHS     6
#define LOG_HIT_GENERIC    7
#define LOG_HIT_HEAD       8
#define LOG_HIT_CHEST      9
#define LOG_HIT_STOMACH    10
#define LOG_HIT_LEFTARM    11
#define LOG_HIT_RIGHTARM   12
#define LOG_HIT_LEFTLEG    13
#define LOG_HIT_RIGHTLEG   14
#define LOG_HIT_NUM        15

#define CLUTCH_LAST        0
#define CLUTCH_VERSUS      1
#define CLUTCH_FRAGS       2
#define CLUTCH_WON         3
#define CLUTCH_NUM         4

// Captains Manager standardized phase codes (wm_captain_status 0-8):
// 0 = idle, 1 = selecting, 2 = fight restarts, 3 = fight live.
// 4 = drafting, 5 = ready check, 6 = knife round, 7 = knife vote.
// 8 = halftime ready.

#define WM_VERSION "2.1.1"
#define WM_DESCRIPTION "An automative service for CS:S V34 competitive matches, developed Woobbie & @kam.moh"


/*********************************************************
 *  Forwards
 *********************************************************/
forward void OnLiveOn3();
forward void OnHalfTime();
forward void OnEndMatch();
forward void OnResetHalf();
forward void OnResetMatch();
forward void Warmod_OnWarmup();
forward void Warmod_OnLaunchWarmup();
forward void Warmod_OnHalfSwap();
forward void Warmod_OnHalfSwapStarting();
forward void Warmod_OnLiveStarting();
forward void Warmod_OnMatchCancelled();
forward void Warmod_Captains_OnStatusChange(int newStatus, int oldStatus);
forward void Warmod_OnPlayerReady(int client, bool ready);


/*********************************************************
 *  Natives
 *********************************************************/
native bool Warmod_SetReadySystem(bool enable);
native bool Warmod_IsReadySystemEnabled();
native bool Warmod_SetPlayerReady(int client, bool ready);
native void Warmod_LaunchWarmup();
native void Warmod_ApplyWarmupSettings();
native void Warmod_HalfAutoStart();
native void Warmod_ForceLive();
native int Warmod_CancelHalfAutoLive();
native bool Warmod_IsOvertime();
native bool Warmod_IsHalfTime();
native int Warmod_GetLoserTeam();
native int Warmod_GetCaptainStatus();
native bool Warmod_ShowInfo(int client);
native bool Warmod_IsMatchLive();
native void Warmod_SetPlayerSpawnedThisRound(int client, bool spawned);


/*********************************************************
 *  Stocks
 *********************************************************/


//Returns true if client index is valid and fully connected in game.
stock bool IsValidClient(int client)
{
	return (client >= 1 && client <= MaxClients && IsClientInGame(client));
}


// Get the standard logstring ("player<userid><authid><team>").
stock int CS_GetLogString(int client, char[] LogString, int size)
{
	if (!IsValidClient(client))
		return -1;

	char player_name[MAX_NAME_LENGTH];
	char authid[32];
	char team[16];
	
	GetClientName(client, player_name, sizeof(player_name));
	GetClientAuthId(client, AuthId_Steam2, authid, sizeof(authid));
	int userid = GetClientUserId(client);
	
	int clientTeam = GetClientTeam(client);
	if (clientTeam == TERRORIST_TEAM)
	{
		strcopy(team, sizeof(team), "TERRORIST");
	}
	else if (clientTeam == COUNTER_TERRORIST_TEAM)
	{
		strcopy(team, sizeof(team), "CT");
	}
	else if (clientTeam == SPECTATOR_TEAM)
	{
		strcopy(team, sizeof(team), "Spectator");
	}
	else
	{
		strcopy(team, sizeof(team), "Unassigned");
	}
	
	Format(LogString, size, "%s<%d><%s><%s>", player_name, userid, authid, team);
	return client;
}


//Get advanced logstring with coordinates, angles, and health/armor.
stock int CS_GetAdvLogString(int client, char[] LogString, int size)
{
	if (!IsValidClient(client))
		return -1;
	
	char player_name[MAX_NAME_LENGTH];
	char authid[32];
	char team[16];
	float player_origin[3];
	float eye_angles[3];
	
	GetClientName(client, player_name, sizeof(player_name));
	GetClientAuthId(client, AuthId_Steam2, authid, sizeof(authid));
	int userid = GetClientUserId(client);
	
	int clientTeam = GetClientTeam(client);
	if (clientTeam == TERRORIST_TEAM)
	{
		strcopy(team, sizeof(team), "TERRORIST");
	}
	else if (clientTeam == COUNTER_TERRORIST_TEAM)
	{
		strcopy(team, sizeof(team), "CT");
	}
	else if (clientTeam == SPECTATOR_TEAM)
	{
		strcopy(team, sizeof(team), "Spectator");
	}
	else
	{
		strcopy(team, sizeof(team), "Unassigned");
	}
		
	GetClientAbsOrigin(client, player_origin);
	GetClientEyeAngles(client, eye_angles);

	Format(LogString, size, "%s<%d><%s><%s><%.2f><%.2f><%.2f><%.2f><%.2f><%.2f><%.2f><%.2f><%.2f><%d><%d><%d>", 
		player_name, userid, authid, team, 
		player_origin[0], player_origin[1], player_origin[2] + GetEntPropFloat(client, Prop_Send, "m_vecViewOffset[2]"), 
		eye_angles[0], eye_angles[1], eye_angles[2], 
		GetEntPropFloat(client, Prop_Send, "m_vecVelocity[0]"), GetEntPropFloat(client, Prop_Send, "m_vecVelocity[1]"), GetEntPropFloat(client, Prop_Send, "m_vecVelocity[2]"), 
		GetEntProp(client, Prop_Send, "m_iHealth"), GetEntProp(client, Prop_Send, "m_ArmorValue"), GetEntProp(client, Prop_Send, "m_bHasHelmet"));

	return client;
}


//Format money integer with commas safely (e.g., 16000 -> 16,000). 
stock void IntToMoney(int OldMoney, char[] NewMoney, int size)
{
	char OldMoneyStr[16];
	IntToString(OldMoney, OldMoneyStr, sizeof(OldMoneyStr));

	int len = strlen(OldMoneyStr);
	int outIdx = 0;

	for (int i = 0; i < len && outIdx < size - 1; i++)
	{

		if (i > 0 && (len - i) % 3 == 0)
		{
			NewMoney[outIdx++] = ',';
			if (outIdx >= size - 1) break;
		}
		NewMoney[outIdx++] = OldMoneyStr[i];
	}
	NewMoney[outIdx] = '\0';
}

//Get opposite team (T -> CT, CT -> T).
stock int GetOtherTeam(int team)
{
	if (team == TERRORIST_TEAM)
		return COUNTER_TERRORIST_TEAM;
	else if (team == COUNTER_TERRORIST_TEAM)
		return TERRORIST_TEAM;
	
	return 0;
}

//Swap all players to opposite team (Causes player death).
stock void CS_SwapTeams()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsValidClient(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			ChangeClientTeam(i, GetOtherTeam(GetClientTeam(i)));
		}
	}
}

// Swap all players to opposite team, relocate them to new team spawn and assign proper team models
stock void CS_SwapTeamsChoice()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsValidClient(i) && GetClientTeam(i) > 1)
		{
			if (IsClientSourceTV(i)) 
				continue;

			int other_team = GetOtherTeam(GetClientTeam(i));
			CS_SwitchTeam(i, other_team);

			// Strip weapons before relocation
			for (int slot = 0; slot < 5; slot++)
			{
				int w = -1;
				while ((w = GetPlayerWeaponSlot(i, slot)) != -1)
				{
					RemovePlayerItem(i, w);
					AcceptEntityInput(w, "Kill");
				}
			}

			// Force In-Game joining state and valid class index so the engine never blocks spawn
			if (HasEntProp(i, Prop_Send, "m_iJoiningState"))
			{
				SetEntProp(i, Prop_Send, "m_iJoiningState", 0);
			}

			int classId = 1;
			if (HasEntProp(i, Prop_Send, "m_iClass"))
			{
				classId = GetEntProp(i, Prop_Send, "m_iClass");
				if (classId < 1 || classId > 4)
				{
					classId = 1;
				}
				SetEntProp(i, Prop_Send, "m_iClass", classId);
			}

			// Set new team playermodel
			if (other_team == TERRORIST_TEAM)
			{
				if (!IsModelPrecached("models/player/t_phoenix.mdl"))
				{
					PrecacheModel("models/player/t_phoenix.mdl", true);
				}
				SetEntityModel(i, "models/player/t_phoenix.mdl");
			}
			else if (other_team == COUNTER_TERRORIST_TEAM)
			{
				if (!IsModelPrecached("models/player/ct_urban.mdl"))
				{
					PrecacheModel("models/player/ct_urban.mdl", true);
				}
				SetEntityModel(i, "models/player/ct_urban.mdl");
			}

			// Physically move and respawn the player in their new team spawn
			CS_RespawnPlayer(i);
		}
	}
}

//Return number of real players currently on T or CT.
stock int CS_GetPlayingCount()
{
	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsValidClient(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			count++;
		}
	}
	return count;
}

//Equip the specified client with the knife.
stock void CS_EquipKnife(int client)
{
	if (IsValidClient(client) && IsPlayerAlive(client))
	{
		FakeClientCommand(client, "use weapon_knife");
	}
}

//Strip all weapons except knife (slot 2) and C4 (slot 4).
stock bool CS_StripButKnife(int client, bool equip=true)
{
	if (!IsValidClient(client) || !IsPlayerAlive(client) || GetClientTeam(client) <= 1)
	{
		return false;
	}
	
	int item_index;
	for (int i = 0; i < 5; i++)
	{
		// Skip knife (2) and bomb (4)
		if (i == 2 || i == 4)
		{
			continue;
		}
		
		while ((item_index = GetPlayerWeaponSlot(client, i)) != -1)
		{
			RemovePlayerItem(client, item_index);
			AcceptEntityInput(item_index, "Kill");
		}
	}
	
	if (equip)
	{
		CS_EquipKnife(client);
	}

	return true;
}

//Return number of alive players on a given team.
stock int GetNumAlive(int team)
{
	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsValidClient(i) && IsPlayerAlive(i) && GetClientTeam(i) == team)
		{
			count++;
		}
	}
	return count;
}

//Remove filesystem invalid characters.
stock void StripFilename(char[] filename, int size)
{
	ReplaceString(filename, size, "\\", "");
	ReplaceString(filename, size, "/", "");
	ReplaceString(filename, size, ":", "");
	ReplaceString(filename, size, "*", "");
	ReplaceString(filename, size, "?", "");
	ReplaceString(filename, size, "<", "");
	ReplaceString(filename, size, ">", "");
	ReplaceString(filename, size, "|", "");
	ReplaceString(filename, size, ";", "");
	ReplaceString(filename, size, "-", "+");
	ReplaceString(filename, size, " ", "_");
}

//Convert string to lowercase safely without over-indexing.
stock void StringToLower(char[] input, int size)
{
	for (int i = 0; i < size && input[i] != '\0'; i++)
	{
		input[i] = CharToLower(input[i]);
	}
}

//Change integer ConVar silently without notifying players.
stock void SetConVarIntHidden(Handle cvar, int value)
{
	int flags = GetConVarFlags(cvar);
	SetConVarFlags(cvar, flags & ~FCVAR_NOTIFY);
	SetConVarInt(cvar, value);
	SetConVarFlags(cvar, flags);
}

//Change string ConVar silently without notifying players.
stock void SetConVarStringHidden(Handle cvar, const char[] value)
{
	int flags = GetConVarFlags(cvar);
	SetConVarFlags(cvar, flags & ~FCVAR_NOTIFY);
	SetConVarString(cvar, value);
	SetConVarFlags(cvar, flags);
}
