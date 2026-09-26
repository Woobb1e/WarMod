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

/* Captains Manager standardized phase codes (wm_captain_status 0-8):
   0 = idle, 1 = selecting, 2 = fight restarts, 3 = fight live,
   4 = drafting, 5 = ready check, 6 = knife round, 7 = knife vote,
   8 = halftime ready. */

#define WM_VERSION "1.8.7"
#define WM_DESCRIPTION "An automative service for CS:S V34 competitive matches, developed by GameTech, modified by Woobie & Kam"


/*********************************************************
 *  called when a match starts LiveOn3 
 * 
 * @noreturn		
 *********************************************************/
forward void OnLiveOn3();


/*********************************************************
 *  called when a match reaches half time
 *  includes when in overtime
 * 
 * @noreturn
 *********************************************************/
forward void OnHalfTime();


/*********************************************************
 *  called when a match reaches full time
 *  not called if match is prematurely reset
 * 
 * @noreturn
 *********************************************************/
forward void OnEndMatch();


/*********************************************************
 *  called when a match half is reset
 *  only occurs if match was currently underway
 * 
 * @noreturn
 *********************************************************/
forward void OnResetHalf();


/*********************************************************
 *  called when a match is reset
 *  only occurs if match was currently underway
 * 
 * @noreturn
 *********************************************************/
forward void OnResetMatch();


/*********************************************************
 *  called whenever the server (re)enters warmup:
 *  !cm (!cancelmatch), !fe (!forceend), !nl (!cancelhalf)
 *  or automatically after a match ends
 *
 * @noreturn
 *********************************************************/
forward void Warmod_OnWarmup();


/*********************************************************
 *  called when "Start Listen" is clicked in the menu plugin
 *  (or when Warmod_LaunchWarmup is called)
 * 
 * @noreturn
 *********************************************************/
forward void Warmod_OnLaunchWarmup();


/*********************************************************
 *  called when teams are swapped at half time
 * 
 * @noreturn
 *********************************************************/
forward void Warmod_OnHalfSwap();


/*********************************************************
 *  called when the match LO3 countdown begins
 * 
 * @noreturn
 *********************************************************/
forward void Warmod_OnLiveStarting();


/*********************************************************
 *  called when a match is cancelled via !cm
 * 
 * @noreturn
 *********************************************************/
forward void Warmod_OnMatchCancelled();


/*********************************************************
 *  called whenever the Captains Manager phase changes.
 *  provided by the warmod_manager_captain plugin.
 *
 * @param newStatus	new phase code (0-8)
 * @param oldStatus	previous phase code
 * @noreturn
 *********************************************************/
forward void Warmod_Captains_OnStatusChange(int newStatus, int oldStatus);


/*********************************************************
 *  fired whenever the core marks a player ready/unready
 *  (chat .ready funnel, native pushes)
 *
 * @param client	affected player
 * @param ready		new ready state
 * @noreturn
 *********************************************************/
forward void Warmod_OnPlayerReady(int client, bool ready);


/*********************************************************
 *  enable or disable the ready-up system from another plugin
 *  provided by the warmod core plugin
 *
 * @param enable	true = turn the ready system on
 * @return		true on success, false otherwise
 *********************************************************/
native bool Warmod_SetReadySystem(bool enable);


/*********************************************************
 *  true when the core ready system is currently enabled.
 *  Provided by the warmod core plugin; optional native.
 *
 * @return		true = ready system enabled, false = disabled
 *********************************************************/
native bool Warmod_IsReadySystemEnabled();


/*********************************************************
 *  set the ready-up flag of a player in the core ready list
 *  Provided by the warmod core plugin; optional native.
 *
 * @param client    client index (in-game, not a bot)
 * @param ready     true = ready, false = not ready
 * @return          true on success, false on invalid client
 *********************************************************/
native bool Warmod_SetPlayerReady(int client, bool ready);


/*********************************************************
 *  launch warmup: enable the ready system and show the ready panel
 *  provided by the warmod core plugin
 *  used by the menu plugin when "Start Listen" is clicked
 *
 * @noreturn
 *********************************************************/
native void Warmod_LaunchWarmup();


/*********************************************************
 *  apply the full warmup configuration (execs ruleset_warmup.cfg)
 *  and reset match state. Provided by the warmod core plugin.
 *  Used by the menu plugin on "Start Listen".
 *
 * @noreturn
 *********************************************************/
native void Warmod_ApplyWarmupSettings();


/*********************************************************
 *  auto-start second half after 10 seconds at halftime
 *  (skips the ready system). Provided by the warmod core plugin.
 *
 * @noreturn
 *********************************************************/
native void Warmod_HalfAutoStart();


/*********************************************************
 *  start the Live-on-3 countdown from another plugin
 *
 * @noreturn
 *********************************************************/
native void Warmod_ForceLive();


/*********************************************************
 *  cancel the halftime auto-live timer
 *
 * @return      1 if a timer was cancelled, 0 otherwise
 *********************************************************/
native int Warmod_CancelHalfAutoLive();


/*********************************************************
 *  true while the current match is in overtime
 *  Provided by the warmod core plugin; optional native.
 *
 * @return		true in overtime, false otherwise
 *********************************************************/
native bool Warmod_IsOvertime();


/*********************************************************
 *  get the loser team index (2=T, 3=CT, -1=Tie)
 *
 * @return		team index
 *********************************************************/
native int Warmod_GetLoserTeam();


/*********************************************************
 *  current Captains Manager phase code (0-8).
 *  provided by the warmod_manager_captain plugin.
 *
 * @return		phase code
 *********************************************************/
native int Warmod_GetCaptainStatus();


/*********************************************************
 *  get the logstring ("player<userid><authid><team>") for the specified client
 * 
 * @param  client		the client index to get name for
 * @param  String:LogString	the buffer to save the logstring in
 * @param  size			the size of the buffer
 * @return 			client index, or -1 on not connected
 *********************************************************/
stock int CS_GetLogString(int client, char[] LogString, int size)
{
	if (client == 0 || !IsClientInGame(client))
		return -1;

	char player_name[32];
	char authid[32];
	char team[32];
	
	GetClientName(client, player_name, sizeof(player_name));
	GetClientAuthId(client, AuthId_Steam2, authid, sizeof(authid));
	int userid = GetClientUserId(client);
	
	if (GetClientTeam(client) == TERRORIST_TEAM)
	{
		team = "TERRORIST";
	}
	else if (GetClientTeam(client) == COUNTER_TERRORIST_TEAM)
	{
		team = "CT";
	}
	else if (GetClientTeam(client) == SPECTATOR_TEAM)
	{
		team = "Spectator";
	}
	
	Format(LogString, size, "%s<%d><%s><%s>", player_name, userid, authid, team);

	return client;
}


/*********************************************************
 *  get the advanced logstring for the specified client
 * 
 * @param  client		the client index to get name for
 * @param  String:LogString	the buffer to save the logstring in
 * @param  size			the size of the buffer
 * @return 			client index, or -1 on not connected
 *********************************************************/
stock int CS_GetAdvLogString(int client, char[] LogString, int size)
{
	if (client == 0 || !IsClientConnected(client))
	{
		return -1;
	}
	
	char player_name[32];
	char authid[32];
	char team[32];
	float player_origin[3];
	float eye_angles[3];
	
	GetClientName(client, player_name, sizeof(player_name));
	GetClientAuthId(client, AuthId_Steam2, authid, sizeof(authid));
	int userid = GetClientUserId(client);
	
	if (GetClientTeam(client) == TERRORIST_TEAM)
	{
		team = "TERRORIST";
	}
	else if (GetClientTeam(client) == COUNTER_TERRORIST_TEAM)
	{
		team = "CT";
	}
	else if (GetClientTeam(client) == SPECTATOR_TEAM)
	{
		team = "Spectator";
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


/*********************************************************
 *  get the comma'd string version of an integer
 * 
 * @param  OldMoney		the integer to convert
 * @param  String:NewMoney	the buffer to save the string in
 * @param  size			the size of the buffer
 * @noreturn
 *********************************************************/
stock void IntToMoney(int OldMoney, char[] NewMoney, int size)
{
	char Temp[32];
	char OldMoneyStr[32];
	int tempChar;
	int RealLen = 0;

	IntToString(OldMoney, OldMoneyStr, sizeof(OldMoneyStr));

	for (int i = strlen(OldMoneyStr) - 1; i >= 0; i--)
	{
		if (RealLen % 3 == 0 && RealLen != strlen(OldMoneyStr) && i != strlen(OldMoneyStr)-1)
		{
			tempChar = OldMoneyStr[i];
			Format(Temp, sizeof(Temp), "%s,%s", tempChar, Temp);
		}
		else
		{
			tempChar = OldMoneyStr[i];
			Format(Temp, sizeof(Temp), "%s%s", tempChar, Temp);
		}
		RealLen++;
	}
	Format(NewMoney, size, "%s", Temp);
}


/*********************************************************
 *  get the team index opposite to the specified team
 * 
 * @param  team		team index to get opposite of
 * @return		opposite team index, or false on error
 *********************************************************/
stock int GetOtherTeam(int team)
{
	if (team == 2)
	{
		return 3;
	}
	else if (team == 3)
	{
		return 2;
	}
	else
	{
		return 0;
	}
}


/*********************************************************
 *  swap all players to the opposite team
 * 
 * @noreturn
 *********************************************************/
stock void CS_SwapTeams()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			ChangeClientTeam(i, GetOtherTeam(GetClientTeam(i)));
		}
	}
}


/*********************************************************
 *  swap all players to the opposite team using CS_SwitchTeam (no kill)
 *  so the character-select panel opens naturally
 * 
 * @noreturn
 *********************************************************/
stock void CS_SwapTeamsChoice()
{
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && GetClientTeam(i) > 1)
		{
			if (IsClientSourceTV(i)) continue;

			int other_team = GetOtherTeam(GetClientTeam(i));
			CS_SwitchTeam(i, other_team);

			if (IsFakeClient(i))
			{
				CS_RespawnPlayer(i);
			}
		}
	}
}


/*********************************************************
 *  returns number of clients currently playing on a team
 * 
 * @return		count
 *********************************************************/
stock int CS_GetPlayingCount()
{
	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			count++;
		}
	}
	return count;
}


/*********************************************************
 *  strip all weapons from specified client except the knife
 * 
 * @noreturn
 *********************************************************/
stock bool CS_StripButKnife(int client, bool equip=true)
{
	if (!IsClientInGame(client) || GetClientTeam(client) <= 1)
	{
		return false;
	}
	
	int item_index;
	for (int i = 0; i < 5; i++)
	{
		if (i == 2 || i == 4)
		{
			continue;
		}
		while ((item_index = GetPlayerWeaponSlot(client, i)) != -1)
		{
			RemovePlayerItem(client, item_index);
			RemoveEdict(item_index);
		}
	}
	
	if (equip)
	{
		CS_EquipKnife(client);
	}

	return true;
}


/*********************************************************
 *  return the number of players alive on a given team
 * 
 * @noreturn
 *********************************************************/
stock int GetNumAlive(int team)
{
	int count = 0;
	for (int i = 1; i < MaxClients; i++)
	{
		if (IsClientInGame(i) && IsPlayerAlive(i) && GetClientTeam(i) == team)
		{
			count++;
		}
	}
	return count;
}


/*********************************************************
 *  Equip the specified client with the knife
 * 
 * @noreturn
 *********************************************************/
stock void CS_EquipKnife(int client)
{
	FakeClientCommand(client, "use weapon_knife");
}


/*********************************************************
 *  Removing filename invalid characters
 * 
 * @noreturn
 *********************************************************/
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


/*********************************************************
 *  Converting a string to lowercase
 * 
 * @noreturn
 *********************************************************/
stock void StringToLower(char[] input, int size)
{
	for (int i = 0; i < size; i++)
	{
		input[i] = CharToLower(input[i]);
	}
}


/*********************************************************
 *  Hide setting an int cvar
 * 
 * @noreturn
 *********************************************************/
stock void SetConVarIntHidden(Handle cvar, int value)
{
	char cvar_name[64];
	char value_string[512];
	int flags = GetConVarFlags(cvar);
	SetConVarFlags(cvar, flags & ~FCVAR_NOTIFY);
	SetConVarInt(cvar, value);
	GetConVarName(cvar, cvar_name, sizeof(cvar_name));
	IntToString(value, value_string, sizeof(value_string));
	SetConVarFlags(cvar, flags);
}


/*********************************************************
 *  Hide setting a string cvar
 * 
 * @noreturn
 *********************************************************/
stock void SetConVarStringHidden(Handle cvar, const char[] value)
{
	char cvar_name[64];
	int flags = GetConVarFlags(cvar);
	SetConVarFlags(cvar, flags & ~FCVAR_NOTIFY);
	SetConVarString(cvar, value);
	GetConVarName(cvar, cvar_name, sizeof(cvar_name));
	SetConVarFlags(cvar, flags);
}