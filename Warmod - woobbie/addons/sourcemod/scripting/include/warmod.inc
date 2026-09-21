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

#define	LOG_HIT_SHOTS      0
#define	LOG_HIT_HITS       1
#define	LOG_HIT_KILLS      2
#define	LOG_HIT_HEADSHOTS  3
#define	LOG_HIT_TEAMKILLS  4
#define	LOG_HIT_DAMAGE     5
#define	LOG_HIT_DEATHS     6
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

#define WM_VERSION "1.8.5"
#define WM_DESCRIPTION "An automative service for CS:S V34 competitive matches, developed by GameTech, modified by Woobie & Kam"


/*********************************************************
 *  called when a match starting LiveOn3 
 * 
 * @noreturn		
 *********************************************************/
forward OnLiveOn3();


/*********************************************************
 *  called when a match reaches half time
 *  includes when in overtime
 * 
 * @noreturn
 *********************************************************/
forward OnHalfTime();


/*********************************************************
 *  called when a match reaches full time
 *  not called if match is prematurely reset
 * 
 * @noreturn
 *********************************************************/
forward OnEndMatch();


/*********************************************************
 *  called when a match half is reset
 *  only occurs if match was currently underway
 * 
 * @noreturn
 *********************************************************/
forward OnResetHalf();


/*********************************************************
 *  called when a match is reset
 *  only occurs if match was currently underway
 * 
 * @noreturn
 *********************************************************/
forward OnResetMatch();

/*********************************************************
 *  called whenever the server (re)enters warmup:
 *  !cm (!cancelmatch), !fe (!forceend), !nl (!cancelhalf)
 *  or automatically after a match ends
 *
 * @noreturn
 *********************************************************/
forward Warmod_OnWarmup();

/*********************************************************
 *  enable or disable the ready-up system from another plugin
 *  provided by the warmod core plugin
 *
 * @param enable
		
true = turn the ready system on
 * @noreturn
 *********************************************************/
native bool Warmod_SetReadySystem(bool enable);



/*********************************************************
 *  true when the core ready system is currently enabled.
 *  Lets another plugin verify the ready system state (and
 *  re-assert OFF) without spamming the game log.
 *  Provided by the warmod core plugin; optional native.
 *
 * @return          true = ready system enabled, false = disabled
 *********************************************************/
native bool Warmod_IsReadySystemEnabled();



/*********************************************************
 *  set the ready-up flag of a player in the core ready list
 *  (this is what the "!info" ready panel displays). Sets the
 *  panel flag only - it does NOT run CheckReady(), so it can
 *  never auto-trigger the knife round / live.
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
 *  (e.g. the leaver/AFK manager re-arming auto-live after
 *  kicking a player who never picked a character).
 *  Same path as the admin !lo3 command.
 *
 * @noreturn
 *********************************************************/
native void Warmod_ForceLive();


/*********************************************************
 *  cancel the halftime auto-live timer (for the leaver/AFK
 *  manager when a player hasn't picked a character yet).
 *
 * @return      1 if a timer was cancelled, 0 otherwise
 *********************************************************/
native int Warmod_CancelHalfAutoLive();


/*********************************************************
 *  get the logstring ("player<userid><authid><team>") for the specified client
 * 
 * @param  client		the client index to get name for
 * @param  String:LogString	the buffer to save the logstring in
 * @param  size			the size of the buffer
 * @return 			-1 on not connected
 *				client index
 *********************************************************/

stock CS_GetLogString(client, String:LogString[], size)
{
	if (client == 0 || !IsClientInGame(client))
		return -1;

	new String:player_name[32];
	new userid;
	new String:authid[32];
	new String:team[32];
	
	GetClientName(client, player_name, sizeof(player_name));
	GetClientAuthId(client, AuthId_Steam2, authid, sizeof(authid));
	userid = GetClientUserId(client);
	
	if (GetClientTeam(client) == TERRORIST_TEAM)
	{
		team = "TERRORIST";
	}
	else if(GetClientTeam(client) == COUNTER_TERRORIST_TEAM)
	{
		team = "CT";
	}
	else if(GetClientTeam(client) == SPECTATOR_TEAM)
	{
		team = "Spectator";
	}
	
	Format(LogString, size, "%s<%d><%s><%s>", player_name, userid, authid, team);

	return client;
}


/*********************************************************
 *  get the advanced logstring ("player<userid><authid><team><origin_x><origin_y><origin_z><velocity_x><velocity_y><velocity_z><health><armour><helmut>") for the specified client
 * 
 * @param  client		the client index to get name for
 * @param  String:LogString	the buffer to save the logstring in
 * @param  size			the size of the buffer
 * @return 			-1 on not connected
 *				client index
 *********************************************************/

stock CS_GetAdvLogString(client, String:LogString[], size)
{
	if (client == 0 || !IsClientConnected(client))
	{
		return -1;
	}
	
	new String:player_name[32];
	new userid;
	new String:authid[32];
	new String:team[32];
	new Float:player_origin[3];
	new Float:eye_angles[3];
	
	GetClientName(client, player_name, sizeof(player_name));
	GetClientAuthId(client, AuthId_Steam2, authid, sizeof(authid));
	userid = GetClientUserId(client);
	
	if (GetClientTeam(client) == TERRORIST_TEAM)
	{
		team = "TERRORIST";
	}
	else if(GetClientTeam(client) == COUNTER_TERRORIST_TEAM)
	{
		team = "CT";
	}
	else if(GetClientTeam(client) == SPECTATOR_TEAM)
	{
		team = "Spectator";
	}
		
	GetClientAbsOrigin(client, player_origin);
	GetClientEyeAngles(client, eye_angles);

	Format(LogString, size, "%s<%d><%s><%s><%.2f><%.2f><%.2f><%.2f><%.2f><%.2f><%.2f><%.2f><%.2f><%d><%d><%d>", player_name, userid, authid, team, player_origin[0], player_origin[1], player_origin[2] + GetEntPropFloat(client, Prop_Send, "m_vecViewOffset[2]"), eye_angles[0], eye_angles[1], eye_angles[2], GetEntPropFloat(client, Prop_Send, "m_vecVelocity[0]"), GetEntPropFloat(client, Prop_Send, "m_vecVelocity[1]"), GetEntPropFloat(client, Prop_Send, "m_vecVelocity[2]"), GetEntProp(client, Prop_Send, "m_iHealth"), GetEntProp(client, Prop_Send, "m_ArmorValue"), GetEntProp(client, Prop_Send, "m_bHasHelmet"));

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

stock IntToMoney(OldMoney, String:NewMoney[], size)
{
	new String:Temp[32];
	new String:OldMoneyStr[32];
	new tempChar;
	new RealLen = 0;

	IntToString(OldMoney, OldMoneyStr, sizeof(OldMoneyStr));

	for (new i = strlen(OldMoneyStr) - 1; i >= 0; i--)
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
 * @return		false on error
 *			team index
 *********************************************************/

stock GetOtherTeam(team)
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
		return false;
	}
}


/*********************************************************
 *  swap all players to the opposite team
 *  allows for skin choice
 * 
 * @noreturn
 *********************************************************/

stock CS_SwapTeams()
{
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			ChangeClientTeam(i, GetOtherTeam(GetClientTeam(i)));
		}
	}
}

/*
 * swap all players to the opposite team using CS_SwitchTeam (no kill)
 * so the character-select panel opens, like a fresh join
 *
 * @noreturn
 */

stock CS_SwapTeamsChoice()
{
	for (new i = 1; i <= MaxClients; i++)
{
		if (IsClientInGame(i) && GetClientTeam(i) > 1)
		{
			if (IsClientSourceTV(i)) continue;

			new other_team = GetOtherTeam(GetClientTeam(i));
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
 * return		count
 *********************************************************/

stock CS_GetPlayingCount()
{
	new count;
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			count++;
		}
	}
	return count;
}


/*********************************************************
 *  strip all weapons from specified client but the knife
 * 
 * @noreturn
 *********************************************************/

stock CS_StripButKnife(client, bool:equip=true)
{
	if (!IsClientInGame(client) || GetClientTeam(client) <= 1)
	{
		return false;
	}
	
	new item_index;
	for (new i = 0; i < 5; i++)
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

stock GetNumAlive(team)
{
	new count;
	for (new i = 1; i < MaxClients; i++)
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

stock CS_EquipKnife(client)
{
	FakeClientCommand(client, "use weapon_knife");
}


/*********************************************************
 *  Removing filename invalid characters
 * 
 * @noreturn
 *********************************************************/

stock StripFilename(String:filename[], size)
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

stock StringToLower(String:input[], size)
{
	for (new i = 0; i < size; i++)
	{
		input[i] = CharToLower(input[i]);
	}
}


/*********************************************************
 *  Hide setting an int cvar
 * 
 * @noreturn
 *********************************************************/
 
stock SetConVarIntHidden(Handle:cvar, const value)
{
	new String:cvar_name[64];
	new String:value_string[512];
	new flags = GetConVarFlags(cvar);
	SetConVarFlags(cvar, flags & ~FCVAR_NOTIFY);
	SetConVarInt(cvar, value);
	GetConVarName(cvar, cvar_name, sizeof(cvar_name));
	IntToString(value, value_string, sizeof(value_string));
	//Steam_SetRule(cvar_name, value_string);
	SetConVarFlags(cvar, flags);
}


/*********************************************************
 *  Hide setting a string cvar
 * 
 * @noreturn
 *********************************************************/
 
stock SetConVarStringHidden(Handle:cvar, String:value[])
{
	new String:cvar_name[64];
	new flags = GetConVarFlags(cvar);
	SetConVarFlags(cvar, flags & ~FCVAR_NOTIFY);
	SetConVarString(cvar, value);
	GetConVarName(cvar, cvar_name, sizeof(cvar_name));
	//Steam_SetRule(cvar_name, value);
	SetConVarFlags(cvar, flags);
}
