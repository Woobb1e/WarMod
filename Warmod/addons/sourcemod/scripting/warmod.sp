#pragma semicolon 1
#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <sdkhooks>
#include <warmod>
#undef REQUIRE_PLUGIN
#include <adminmenu>
#include <clientmod>
#include <clientmod/multicolors>

/*  Chat look  */

#define PREFIX       "{lightgreen}[{default}LN{lightgreen}]{white}"

/* player info */

new g_player_list[MAXPLAYERS + 1];
new bool:g_cancel_list[MAXPLAYERS + 1];
new bool:g_bInfoPanelOpen[MAXPLAYERS + 1];
new String:user_damage[MAXPLAYERS + 1][DMG_MSG_SIZE];
new bool:g_bSpawnProtected[MAXPLAYERS + 1];
new bool:g_bAwaitingWarmupClass[MAXPLAYERS + 1];
new g_iJoinClassRetry[MAXPLAYERS + 1];
new Handle:g_hSpawnProtectionTimer[MAXPLAYERS + 1] = {INVALID_HANDLE, ...};

new g_scores[2][2];
new g_scores_overtime[2][256][2];
new g_overtime_count = 0;

new g_i_ragdolls = -1;
new g_i_account = -1;
new g_i_frags = -1;
new g_i_deaths = -1;
new g_iCountdown = 5;
new g_iTeamManager[4] = {-1, -1, -1, -1};

/* miscellaneous */

new String:g_map[64];
new Handle:g_cleaner_timer = INVALID_HANDLE;
new Handle:g_h_hud_timer = INVALID_HANDLE;
new Float:g_fLastHudResend = 0.0;
new Handle:g_hCountdownTimer = INVALID_HANDLE;

/* stats */

new bool:g_log_warmod_dir = false;
new String:g_log_filename[256];
new Handle:g_log_file = INVALID_HANDLE;
new String:weapon_list[][] =
{"ak47","m4a1","awp","deagle","mp5navy","aug","p90","famas","galil","scout","g3sg1","hegrenade","usp", "glock","m249","m3","elite","fiveseven","mac10","p228","sg550","sg552","tmp","ump45","xm1014","knife","smokegrenade","flashbang"};
new weapon_stats[MAXPLAYERS + 1][NUM_WEAPONS][LOG_HIT_NUM];
new clutch_stats[MAXPLAYERS + 1][CLUTCH_NUM];
new String:last_weapon[MAXPLAYERS + 1][64];
new bool:g_planted = false;
new Handle:g_stats_trace_timer = INVALID_HANDLE;
new bool:g_bPendingEWar = false;

/* Player score preservation across halftime */

new g_saved_kills[MAXPLAYERS + 1];
new g_saved_deaths[MAXPLAYERS + 1];
new bool:g_should_restore_player_scores = false;

/* forwards */

new Handle:g_f_on_launch_warmup = INVALID_HANDLE;
new Handle:g_f_on_lo3 = INVALID_HANDLE;
new Handle:g_f_on_half_time = INVALID_HANDLE;
new Handle:g_f_on_reset_half = INVALID_HANDLE;
new Handle:g_f_on_reset_match = INVALID_HANDLE;
new Handle:g_f_on_end_match = INVALID_HANDLE;
new Handle:g_f_on_live_starting = INVALID_HANDLE;
new Handle:g_f_on_match_cancelled = INVALID_HANDLE;
new Handle:g_f_on_warmup = INVALID_HANDLE;
new Handle:g_f_on_half_swap = INVALID_HANDLE;
new Handle:g_f_on_half_swap_starting = INVALID_HANDLE;
new Handle:g_f_on_player_ready = INVALID_HANDLE;

/* cvars */

new Handle:g_h_force_camera = INVALID_HANDLE;
new Handle:g_h_fade_to_black = INVALID_HANDLE;
new Handle:g_h_active = INVALID_HANDLE;
new Handle:g_h_stats_enabled = INVALID_HANDLE;
new Handle:g_h_stats_method = INVALID_HANDLE;
new Handle:g_h_stats_trace_enabled = INVALID_HANDLE;
new Handle:g_h_stats_trace_delay = INVALID_HANDLE;
new Handle:g_h_rcon_only = INVALID_HANDLE;
new Handle:g_h_global_chat = INVALID_HANDLE;
new Handle:g_h_min_ready = INVALID_HANDLE;
new Handle:g_h_max_players = INVALID_HANDLE;
new Handle:g_h_match_config = INVALID_HANDLE;
new Handle:g_h_live_config = INVALID_HANDLE;
new Handle:g_h_knife_config = INVALID_HANDLE;
new Handle:g_h_end_config = INVALID_HANDLE;
new Handle:g_h_endmatch_ms_delay = INVALID_HANDLE;
new Handle:g_h_round_money = INVALID_HANDLE;
new Handle:g_h_night_vision = INVALID_HANDLE;
new Handle:g_h_bomb_frags = INVALID_HANDLE;
new Handle:g_h_defuse_frags = INVALID_HANDLE;
new Handle:g_h_ingame_scores = INVALID_HANDLE;
new Handle:g_h_max_rounds = INVALID_HANDLE;
new Handle:g_h_warm_up_grens = INVALID_HANDLE;
new Handle:g_h_knife_hegrenade = INVALID_HANDLE;
new Handle:g_h_knife_flashbang = INVALID_HANDLE;
new Handle:g_h_knife_smokegrenade = INVALID_HANDLE;
new Handle:g_h_req_names = INVALID_HANDLE;
new Handle:g_h_show_info = INVALID_HANDLE;
new Handle:g_h_live_override = INVALID_HANDLE;
new Handle:g_h_live_override_knife = INVALID_HANDLE;
new Handle:g_h_auto_swap = INVALID_HANDLE;
new Handle:g_h_ready_system = INVALID_HANDLE;
new Handle:g_h_half_auto_live = INVALID_HANDLE;
new Handle:g_h_auto_knife = INVALID_HANDLE;
new Handle:g_h_auto_kick_team = INVALID_HANDLE;
new Handle:g_h_auto_kick_delay = INVALID_HANDLE;
new Handle:g_h_score_mode = INVALID_HANDLE;
new Handle:g_h_overtime = INVALID_HANDLE;
new Handle:g_h_overtime_mr = INVALID_HANDLE;
new Handle:g_h_overtime_money = INVALID_HANDLE;
new Handle:g_h_auto_record = INVALID_HANDLE;
new Handle:g_h_save_file_dir = INVALID_HANDLE;
new Handle:g_h_prefix_logs = INVALID_HANDLE;
new Handle:g_h_play_out = INVALID_HANDLE;
new Handle:g_h_damage = INVALID_HANDLE;
new Handle:g_h_remove_hint_text = INVALID_HANDLE;
new Handle:g_h_remove_gren_sound = INVALID_HANDLE;
new Handle:g_h_cvar_hide = INVALID_HANDLE;
new Handle:g_h_body_delay = INVALID_HANDLE;
new Handle:g_h_body_remove = INVALID_HANDLE;
new Handle:g_h_deathcam_remove = INVALID_HANDLE;
new Handle:g_h_deathcam_delay = INVALID_HANDLE;
new Handle:g_h_warmup_respawn = INVALID_HANDLE;
new Handle:g_h_spawn_protection = INVALID_HANDLE;
new Handle:g_h_modifiers = INVALID_HANDLE;
new Handle:g_h_status = INVALID_HANDLE;
new Handle:g_h_t = INVALID_HANDLE;
new Handle:g_h_ct = INVALID_HANDLE;
new Handle:g_h_notify_version = INVALID_HANDLE;
new Handle:g_h_t_score = INVALID_HANDLE;
new Handle:g_h_ct_score = INVALID_HANDLE;
new Handle:g_h_mp_startmoney = INVALID_HANDLE;
new Handle:g_h_captains_fight_active = INVALID_HANDLE;

/* ready system */

new Handle:g_m_ready_up = INVALID_HANDLE;
new bool:g_ready_enabled = false;

/* switches */

new bool:g_active = true;
new bool:g_match = false;
new bool:g_live = false;
new bool:g_playing_out = false;
new bool:g_first_half = true;
new bool:g_bPendingHalftimeSwap = false;
new bool:g_overtime = false;
new bool:g_t_money = false;
new bool:g_t_score = false;
new bool:g_t_knife = true;
new bool:g_t_had_knife = false;
new bool:round_end = false;
new bool:g_bRoundFreezeEnded = false;
new bool:g_bSpawnedThisRound[MAXPLAYERS + 1];
new bool:g_bJoinedMidRound[MAXPLAYERS + 1];
new bool:g_bRound1MoneyShown = false;
new Handle:g_hHudSync = INVALID_HANDLE;
new Handle:g_half_auto_timer = INVALID_HANDLE;
new bool:g_bCleanWeaponsDirty = false;
new g_last_needed_hud = -1;
new Handle:g_h_half_wait_timer = INVALID_HANDLE;
new Handle:g_h_lo3_forward_timer = INVALID_HANDLE;
new Handle:g_h_restore_scores_timer = INVALID_HANDLE;
new g_half_wait_ticks = 0;

/* modes */

new g_overtime_mode = 0;

/* teams */

new String:g_t_name[64];
new String:g_ct_name[64];

/* admin menu */

new Handle:g_h_menu = INVALID_HANDLE;

/* deathcam */

new Handle:g_deathcam_delays[MAXPLAYERS + 1] = INVALID_HANDLE;
new bool:g_bWarmupApplied = false;

/* plugin info */

public Plugin:myinfo = {
	name = "warmod",
	author = "Woobbie x @Kam.moh",
	description = WM_DESCRIPTION,
	version = WM_VERSION,
	url = "https://github.com/Woobb1e/WarMod"
};

/* AskPluginLoad2 */

public APLRes:AskPluginLoad2(Handle:myself, bool:late, String:error[], err_max)
{
	RegPluginLibrary("warmod");
	CreateNative("Warmod_SetReadySystem", Native_SetReadySystem);
	CreateNative("Warmod_IsReadySystemEnabled", Native_IsReadySystemEnabled);
	CreateNative("Warmod_LaunchWarmup", Native_LaunchWarmup);
	CreateNative("Warmod_ApplyWarmupSettings", Native_ApplyWarmupSettings);
	CreateNative("Warmod_ForceLive", Native_ForceLive);
	CreateNative("Warmod_CancelHalfAutoLive", Native_CancelHalfAutoLive);
	CreateNative("Warmod_GetLoserTeam", Native_GetLoserTeam);
	CreateNative("Warmod_SetPlayerReady", Native_SetPlayerReady);
	CreateNative("Warmod_IsOvertime", Native_IsOvertime);
	CreateNative("Warmod_IsMatchLive", Native_IsMatchLive);
	CreateNative("Warmod_IsHalfTime", Native_IsHalfTime);
	CreateNative("Warmod_ShowInfo", Native_ShowInfo);
	CreateNative("Warmod_SetPlayerSpawnedThisRound", Native_SetPlayerSpawnedThisRound);
	return APLRes_Success;
}

/* OnPluginStart */

public OnPluginStart()
{
	LoadTranslations("warmod.phrases");

	new Handle:topmenu;
	if (LibraryExists("adminmenu") && ((topmenu = GetAdminTopMenu()) != INVALID_HANDLE))
	{
		OnAdminMenuReady(topmenu);
	}

	g_f_on_lo3 = CreateGlobalForward("OnLiveOn3", ET_Ignore);
	g_f_on_half_time = CreateGlobalForward("OnHalfTime", ET_Ignore);
	g_f_on_reset_half = CreateGlobalForward("OnResetHalf", ET_Ignore);
	g_f_on_reset_match = CreateGlobalForward("OnResetMatch", ET_Ignore);
	g_f_on_end_match = CreateGlobalForward("OnEndMatch", ET_Ignore);
	g_f_on_warmup = CreateGlobalForward("Warmod_OnWarmup", ET_Ignore);
	g_f_on_half_swap = CreateGlobalForward("Warmod_OnHalfSwap", ET_Ignore);
	g_f_on_half_swap_starting = CreateGlobalForward("Warmod_OnHalfSwapStarting", ET_Ignore);
	g_f_on_live_starting = CreateGlobalForward("Warmod_OnLiveStarting", ET_Ignore);
	g_f_on_match_cancelled = CreateGlobalForward("Warmod_OnMatchCancelled", ET_Ignore);
	g_f_on_player_ready = CreateGlobalForward("Warmod_OnPlayerReady", ET_Ignore, Param_Cell, Param_Cell);

	RegConsoleCmd("score", ConsoleScore);
	RegConsoleCmd("wm_version", WMVersion);
	RegConsoleCmd("say", SayChat);
	RegConsoleCmd("say_team", SayTeamChat);
	RegConsoleCmd("buy", RestrictBuy);
	RegConsoleCmd("jointeam", ChooseTeam);
	RegConsoleCmd("spectate", ChooseTeam);
	RegConsoleCmd("wm_readylist", ReadyList);
	RegConsoleCmd("wmrl", ReadyList);

	RegConsoleCmd("wm_cash", AskTeamMoney);

	RegAdminCmd("notlive", NotLive, ADMFLAG_CUSTOM1, "Declares half not live and restarts the round");
	RegAdminCmd("nl", NotLive, ADMFLAG_CUSTOM1, "Declares half not live and restarts the round");
	RegAdminCmd("cancelhalf", NotLive, ADMFLAG_CUSTOM1, "Declares half not live and restarts the round");
	RegAdminCmd("ch", NotLive, ADMFLAG_CUSTOM1, "Declares half not live and restarts the round");

	RegAdminCmd("cancelmatch", CancelMatch, ADMFLAG_CUSTOM1, "Declares match not live and restarts round");
	RegAdminCmd("cm", CancelMatch, ADMFLAG_CUSTOM1, "Declares match not live and restarts round");

	RegAdminCmd("readyup", ReadyToggle, ADMFLAG_CUSTOM1, "Starts or stops the ReadyUp System");
	RegAdminCmd("ru", ReadyToggle, ADMFLAG_CUSTOM1, "Starts or stops the ReadyUp System");

	RegAdminCmd("t", ChangeT, ADMFLAG_CUSTOM1, "Team starting terrorists - Designed for score purposes");
	RegAdminCmd("ct", ChangeCT, ADMFLAG_CUSTOM1, "Team starting counter-terrorists - Designed for score purposes");

	RegAdminCmd("swap", SwapAll, ADMFLAG_CUSTOM1, "Swap all players to the opposite team");

	RegAdminCmd("pwd", ChangePassword, ADMFLAG_PASSWORD, "Set or display the sv_password console variable");
	RegAdminCmd("pw", ChangePassword, ADMFLAG_PASSWORD, "Set or display the sv_password console variable");

	RegAdminCmd("active", ActiveToggle, ADMFLAG_CUSTOM1, "Toggle the wm_active console variable");

	RegAdminCmd("minready", ChangeMinReady, ADMFLAG_CUSTOM1, "Set or display the wm_min_ready console variable");

	RegAdminCmd("maxrounds", ChangeMaxRounds, ADMFLAG_CUSTOM1, "Set or display the wm_max_rounds console variable");

	RegAdminCmd("knife", KnifeOn3, ADMFLAG_CUSTOM1, "Remove all weapons except knife and lo3");
	RegAdminCmd("ko3", KnifeOn3, ADMFLAG_CUSTOM1, "Remove all weapons except knife and lo3");

	RegAdminCmd("cancelknife", CancelKnife, ADMFLAG_CUSTOM1, "Declares knife not live and restarts round");
	RegAdminCmd("ck", CancelKnife, ADMFLAG_CUSTOM1, "Declares knife not live and restarts round");

	RegAdminCmd("forceallready", ForceAllReady, ADMFLAG_CUSTOM1, "Forces all players to become ready");
	RegAdminCmd("far", ForceAllReady, ADMFLAG_CUSTOM1, "Forces all players to become ready");
	RegAdminCmd("forceallunready", ForceAllUnready, ADMFLAG_CUSTOM1, "Forces all players to become unready");
	RegAdminCmd("faur", ForceAllUnready, ADMFLAG_CUSTOM1, "Forces all players to become unready");

	RegAdminCmd("lo3", ForceStart, ADMFLAG_CUSTOM1, "Starts the match regardless of player and ready count");
	RegAdminCmd("forcestart", ForceStart, ADMFLAG_CUSTOM1, "Starts the match regardless of player and ready count");
	RegAdminCmd("fs", ForceStart, ADMFLAG_CUSTOM1, "Starts the match regardless of player and ready count");
	RegAdminCmd("forceend", ForceEnd, ADMFLAG_CUSTOM1, "Ends the match regardless of status");
	RegAdminCmd("fe", ForceEnd, ADMFLAG_CUSTOM1, "Ends the match regardless of status");

	RegAdminCmd("readyon", ReadyOn, ADMFLAG_CUSTOM1, "Turns on or restarts the ReadyUp System");
	RegAdminCmd("ron", ReadyOn, ADMFLAG_CUSTOM1, "Turns on or restarts the ReadyUp System");
	RegAdminCmd("readyoff", ReadyOff, ADMFLAG_CUSTOM1, "Turns off the ReadyUp System if enabled");
	RegAdminCmd("roff", ReadyOff, ADMFLAG_CUSTOM1, "Turns off the ReadyUp System if enabled");

	RegAdminCmd("wm_auto_half_live", Command_AutoHalfLive, ADMFLAG_CUSTOM1, "Arms the halftime auto Live on 3 (fires once all players have respawned after the swap)");
	RegAdminCmd("wmahl", Command_AutoHalfLive, ADMFLAG_CUSTOM1, "Arms the halftime auto Live on 3");

	g_hHudSync = CreateHudSynchronizer();

	g_h_active = CreateConVar("wm_active", "1", "Enable or disable WarMod as active", FCVAR_NOTIFY);
	g_h_stats_enabled = CreateConVar("wm_stats_enabled", "1", "Enable or disable statistical logging");
	g_h_stats_method = CreateConVar("wm_stats_method", "2", "Sets the stats logging method: 0 = UDP stream/server logs, 1 = warmod logs, 2 = both", 0, true, 0.0);
	g_h_stats_trace_enabled = CreateConVar("wm_stats_trace", "0", "Enable or disable updating all player positions, every wm_stats_trace_delay seconds");
	g_h_stats_trace_delay = CreateConVar("wm_stats_trace_delay", "5", "The ammount of time between sending player position updates", 0, true, 0.0);
	g_h_rcon_only = CreateConVar("wm_rcon_only", "0", "Enable or disable admin commands to be only executed via RCON or console");
	g_h_global_chat = CreateConVar("wm_global_chat", "1", "Enable or disable the global chat command (@ prefix in messagemode)");
	g_h_min_ready = CreateConVar("wm_min_ready", "10", "Sets the minimum required ready players to Live on 3");
	g_h_max_players = CreateConVar("wm_max_players", "10", "Sets the maximum players allowed on both teams combined, others will be forced to spectator (0 = unlimited)", 0, true, 0.0);
	g_h_match_config = CreateConVar("wm_match_config", "warmod/ruleset_mr15.cfg", "Sets the match config to load on Live on 3");
	g_h_live_config = CreateConVar("wm_live_config", "warmod/on_match_lo3.cfg", "Sets the Live on 3 config");
	g_h_knife_config = CreateConVar("wm_knife_config", "warmod/on_match_ko3.cfg", "Sets the Knife on 3 config");
	g_h_end_config = CreateConVar("wm_reset_config", "warmod/on_match_end.cfg", "Sets the config to load at the end/reset of a match");
	g_h_endmatch_ms_delay = CreateConVar("wm_endmatch_ms_delay", "3.0", "Seconds to wait before resetting after a match ends", 0, true, 0.0);
	g_h_round_money = CreateConVar("wm_round_money", "1", "Enable or disable a client's team mates money to be displayed at the start of a round (to him only)");
	g_h_night_vision = CreateConVar("wm_block_nightvision", "1", "Enable or disable blocking nightvision");
	g_h_bomb_frags = CreateConVar("wm_bomb_frags", "0", "Enable or disable a player getting 3 points for their bomb explosion");
	g_h_defuse_frags = CreateConVar("wm_defuse_frags", "0", "Enable or disable a player getting 3 points for defusing the bomb");
	g_h_ingame_scores = CreateConVar("wm_ingame_scores", "1", "Enable or disable ingame scores to be showed at the end of each round");
	g_h_max_rounds = CreateConVar("wm_max_rounds", "15", "Sets maxrounds before auto team switch");
	g_h_warm_up_grens = CreateConVar("wm_block_warm_up_grenades", "0", "Enable or disable grenade blocking in warmup");
	g_h_knife_hegrenade = CreateConVar("wm_knife_hegrenade", "0", "Enable or disable giving a player a hegrenade on Knife on 3");
	g_h_knife_flashbang = CreateConVar("wm_knife_flashbang", "0", "Sets how many flashbangs to give a player on Knife on 3", 0, true, 0.0, true, 2.0);
	g_h_knife_smokegrenade = CreateConVar("wm_knife_smokegrenade", "0", "Enable or disable giving a player a smokegrenade on Knife on 3");
	g_h_req_names = CreateConVar("wm_require_names", "0", "Enable or disable the requirement of set team names for lo3");
	g_h_show_info = CreateConVar("wm_show_info", "1", "Enable or disable the display of the Ready System to players");
	g_h_live_override = CreateConVar("wm_live_override", "1", "Enable or disable the override of the execution of wm_live_config and instead uses it's own (wait command fix)");
	g_h_live_override_knife = CreateConVar("wm_live_override_knife", "1", "Enable or disable the override of the execution of wm_knife_config and instead uses it's own (wait command fix)");
	g_h_ready_system = CreateConVar("wm_ready_system", "2", "Ready System Mode: 0 = Off (or managed by external manager), 1 = Warmup Only, 2 = Warmup & Halftimes");
	g_h_half_auto_live = CreateConVar("wm_half_auto_live", "1", "Enable or disable automatic Live on 3 after halftime once all players have respawned/picked a class. Only used when wm_ready_system is 0 or 1");
	g_h_auto_swap = CreateConVar("wm_auto_swap", "1", "Enable or disable the automatic swapping of teams at half time");
	g_h_auto_knife = CreateConVar("wm_auto_knife", "0", "Enable or disable the knife round before going live");
	g_h_auto_kick_team = CreateConVar("wm_auto_kick_team", "0", "Enable or disable the automatic kicking of the losing team");
	g_h_auto_kick_delay = CreateConVar("wm_auto_kick_delay", "10", "Sets the seconds to wait before kicking the losing team", 0, true, 0.0);
	g_h_score_mode = CreateConVar("wm_score_mode", "1", "Sets score mode: 1 = Best Of, 2 = First To (based on wm_max_rounds)");
	g_h_overtime = CreateConVar("wm_overtime", "1", "Sets overtime mode: 0 = off, 1 = Maxrounds (based on wm_overtime_max_rounds), 2 = Sudden Death");
	g_h_overtime_mr = CreateConVar("wm_overtime_max_rounds", "3", "Sets overtime maxrounds", 0, true, 0.0);
	g_h_overtime_money = CreateConVar("wm_overtime_start_money", "10000", "Sets overtime startmoney", 0, true, 0.0);
	g_h_auto_record = CreateConVar("wm_auto_record", "1", "Enable or disable auto SourceTV demo record on Live on 3");
	g_h_save_file_dir = CreateConVar("wm_save_dir", "demos", "Directory to store SourceTV demos and WarMod logs");
	g_h_prefix_logs = CreateConVar("wm_prefix_logs", "1", "Enable or disable the prefixing of \"_\" to uncompleted match SourceTV demos and WarMod logs");
	g_h_play_out = CreateConVar("wm_play_out", "0", "Enable or disable teams required to play out the match even after a winner has been decided");
	g_h_damage = CreateConVar("wm_damage", "1", "Sets player console damage mode: 0 = removed, 1 = on death, 2 = delayed until end of the round");
	g_h_remove_hint_text = CreateConVar("wm_remove_help_hints", "1", "Enable or disable the removal of the help hints");
	g_h_remove_gren_sound = CreateConVar("wm_remove_grenade_sound", "0", "Enable or disable the \"Fire in the Hole\" sound when throwing grenades");
	g_h_cvar_hide = CreateConVar("wm_cvar_hide", "1", "Enable or disable hiding 'Server cvar changed' messages in chat (1 = clean competitive chat, 0 = show notifications)");
	g_h_body_remove = CreateConVar("wm_remove_ragdoll", "1", "Enable or disable the removal of ragdolls after wm_remove_ragdoll_delay seconds of time after death");
	g_h_body_delay = CreateConVar("wm_remove_ragdoll_delay", "2", "The ammount of time to wait before removing corpses", 0, true, 0.0);
	g_h_deathcam_remove = CreateConVar("wm_remove_deathcam", "0", "Enable or disable the switching of views after wm_remove_deathcam_delay seconds of time after death");
	g_h_deathcam_delay = CreateConVar("wm_remove_deathcam_delay", "1.4", "The ammount of time to wait before switching a players view after death", 0, true, 1.4);
	g_h_warmup_respawn = CreateConVar("wm_warmup_respawn", "1", "Enable or disable the respawning of players in warmup");
	g_h_spawn_protection = CreateConVar("wm_spawn_protection", "5", "Sets warmup respawn spawn protection duration in seconds (0 = disabled)", 0, true, 0.0);
	g_h_modifiers = CreateConVar("wm_modifiers", "1", "Enable or disable slight game modifiers (green RCON + short team_say)");
	g_h_status = CreateConVar("wm_status", "0", "WarMod automatically updates this value to the corresponding match status code", FCVAR_NOTIFY);
	g_h_t = CreateConVar("wm_t", DEFAULT_T_NAME, "Team starting terrorists, designed for score and demo naming purposes");
	g_h_ct = CreateConVar("wm_ct", DEFAULT_CT_NAME, "Team starting counter-terrorists, designed for score and demo naming purposes");
	g_h_t_score = CreateConVar("wm_t_score", "0", "WarMod automatically updates this value to the Terrorist's total score");
	g_h_ct_score = CreateConVar("wm_ct_score", "0", "WarMod automatically updates this value to the Counter-Terrorist's total score");
	g_h_notify_version = CreateConVar("wm_notify_version", WM_VERSION, WM_DESCRIPTION, FCVAR_NOTIFY|FCVAR_REPLICATED);
	g_f_on_launch_warmup = CreateGlobalForward("Warmod_OnLaunchWarmup", ET_Ignore);

	g_h_mp_startmoney = FindConVar("mp_startmoney");

	g_i_account = FindSendPropInfo("CCSPlayer", "m_iAccount");
	g_i_ragdolls = FindSendPropInfo("CCSPlayer","m_hRagdoll");

	HookConVarChange(g_h_active, OnActiveChange);
	HookConVarChange(g_h_req_names, OnReqNameChange);
	HookConVarChange(g_h_min_ready, OnMinReadyChange);
	HookConVarChange(g_h_stats_trace_enabled, OnStatsTraceChange);
	HookConVarChange(g_h_stats_trace_delay, OnStatsTraceDelayChange);
	HookConVarChange(g_h_ready_system, OnReadySystemChange);
	HookConVarChange(g_h_t, OnTChange);
	HookConVarChange(g_h_ct, OnCTChange);
	HookConVarChange(g_h_spawn_protection, OnSpawnProtectionChange);
	HookConVarChange(g_h_warmup_respawn, OnWarmupRespawnChange);

	g_h_captains_fight_active = FindConVar("wm_captains_fight_active");
	if (g_h_captains_fight_active != INVALID_HANDLE)
	{
		HookConVarChange(g_h_captains_fight_active, OnCaptainsFightActiveChange);
	}

	HookUserMessage(GetUserMessageId("HintText"), MessageHandler, true);
	HookUserMessage(GetUserMessageId("SendAudio"), MessageHandler, true);
	HookUserMessage(GetUserMessageId("TextMsg"), MessageHandler, true);
	HookUserMessage(GetUserMessageId("RadioText"), Hook_RadioText, true);
	new UserMsg:vgui_msg = GetUserMessageId("VGUIMenu");
	if (vgui_msg != INVALID_MESSAGE_ID)
	{
		HookUserMessage(vgui_msg, Hook_VGUIMenuWarmup, true);
	}

	HookEvent("round_start", Event_Round_Start);
	HookEvent("round_end", Event_Round_End, EventHookMode_Pre);
	AddCommandListener(Listener_JoinClass, "joinclass");
	HookConVarChange(FindConVar("mp_restartgame"), Event_Round_Restart);
	HookEvent("round_freeze_end", Event_Round_Freeze_End);
	HookEvent("server_cvar", Event_ServerCvar, EventHookMode_Pre);

	HookEvent("player_spawn", Event_Player_Spawn);
	HookEvent("player_blind", Event_Player_Blind);
	HookEvent("player_hurt",  Event_Player_Hurt);
	HookEvent("player_death",  Event_Player_Death);
	HookEvent("player_changename", Event_Player_Name);
	HookEvent("player_connect", Event_Player_Connect);
	HookEvent("player_disconnect", Event_Player_Disc);
	HookEvent("player_team", Event_Player_Team);

	HookEvent("bomb_pickup", Event_Bomb_PickUp);
	HookEvent("bomb_dropped", Event_Bomb_Dropped);
	HookEvent("bomb_beginplant", Event_Bomb_Plant_Begin, EventHookMode_Pre);
	HookEvent("bomb_abortplant", Event_Bomb_Plant_Abort);
	HookEvent("bomb_planted", Event_Bomb_Planted);
	HookEvent("bomb_exploded", Event_Bomb_Exploded);
	HookEvent("bomb_begindefuse", Event_Bomb_Defuse_Begin);
	HookEvent("bomb_abortdefuse", Event_Bomb_Defuse_Abort);
	HookEvent("bomb_defused", Event_Bomb_Defused);

	HookEvent("weapon_fire", Event_Weapon_Fire);

	HookEvent("flashbang_detonate", Event_Detonate_Flash);
	HookEvent("smokegrenade_detonate", Event_Detonate_Smoke);
	HookEvent("hegrenade_detonate", Event_Detonate_HeGrenade);

	HookEvent("item_pickup", Event_Item_Pickup);

	CreateTimer(15.0, CheckNames, 0, TIMER_REPEAT);

	for (new i = 1; i <= MaxClients; i++)
	{
		g_bSpawnProtected[i] = false;
		g_hSpawnProtectionTimer[i] = INVALID_HANDLE;
		if (IsClientInGame(i))
		{
			SDKHook(i, SDKHook_OnTakeDamage, Hook_OnTakeDamage);
		}
	}
}

public OnAllPluginsLoaded()
{
	if (g_h_captains_fight_active == INVALID_HANDLE)
	{
		g_h_captains_fight_active = FindConVar("wm_captains_fight_active");
		if (g_h_captains_fight_active != INVALID_HANDLE)
		{
			HookConVarChange(g_h_captains_fight_active, OnCaptainsFightActiveChange);
		}
	}

	if (g_h_captains_fight_active != INVALID_HANDLE)
	{
		new money = (GetConVarBool(g_h_captains_fight_active) || g_t_knife) ? 0 : GetConVarInt(g_h_mp_startmoney);
		for (new client = 1; client <= MaxClients; client++)
		{
			if (IsClientInGame(client) && IsPlayerAlive(client))
			{
				SetEntData(client, g_i_account, money);
			}
		}
	}
}

/* OnMapStart */

public OnMapStart()
{
	g_cleaner_timer = INVALID_HANDLE;
	g_h_hud_timer = INVALID_HANDLE;
	g_stats_trace_timer = INVALID_HANDLE;
	g_bCleanWeaponsDirty = true;
	g_last_needed_hud = -1;
	g_fLastHudResend = 0.0;
	g_iTeamManager[0] = -1;
	g_iTeamManager[1] = -1;
	g_iTeamManager[2] = -1;
	g_iTeamManager[3] = -1;
	GetCurrentMap(g_map, sizeof(g_map));
	StringToLower(g_map, sizeof(g_map));
	SetConVarStringHidden(g_h_notify_version, WM_VERSION);

	if (g_hHudSync == INVALID_HANDLE) {
		g_hHudSync = CreateHudSynchronizer();
	}

	PrecacheModel("models/player/t_phoenix.mdl", true);
	PrecacheModel("models/player/ct_urban.mdl", true);

	if (GetConVarBool(g_h_stats_trace_enabled))
	{
		g_stats_trace_timer = CreateTimer(GetConVarFloat(g_h_stats_trace_delay), Stats_Trace, _, TIMER_REPEAT|TIMER_FLAG_NO_MAPCHANGE);
	}

	ResetMatch(true);
	ToggleBombSites(false);

	g_h_hud_timer = CreateTimer(1.0, Timer_WarmupHUD, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);

	CreateTimer(1.0, Timer_AutoRefreshInfo, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);

	ResetSwitchCameraTimers(false);
}

/* OnMapEnd */

public OnMapEnd()
{
	ResetSwitchCameraTimers(false);

	g_cleaner_timer = INVALID_HANDLE;
	g_h_hud_timer = INVALID_HANDLE;
	g_stats_trace_timer = INVALID_HANDLE;
	RemoveAllSpawnProtection();
}

/* OnPluginEnd */

public OnPluginEnd()
{
	RemoveAllSpawnProtection();
}

/* OnLibraryRemoved */

public OnLibraryRemoved(const String:name[])
{
	if (StrEqual(name, "adminmenu"))
	{
		g_h_menu = INVALID_HANDLE;
	}
}

/* OnAdminMenuReady */

public OnAdminMenuReady(Handle:topmenu)
{
	if (topmenu == g_h_menu)
	{
		return;
	}

	g_h_menu = topmenu;
	new TopMenuObject:new_menu = AddToTopMenu(g_h_menu, "WarModCommands", TopMenuObject_Category, MenuHandler, INVALID_TOPMENUOBJECT);

	if (new_menu == INVALID_TOPMENUOBJECT)
	{
		return;
	}

	AddToTopMenu(g_h_menu, "forcestart", TopMenuObject_Item, MenuHandler, new_menu, "forcestart", ADMFLAG_CUSTOM1);
	AddToTopMenu(g_h_menu, "readyup", TopMenuObject_Item, MenuHandler, new_menu, "readyup", ADMFLAG_CUSTOM1);
	AddToTopMenu(g_h_menu, "knife", TopMenuObject_Item, MenuHandler, new_menu, "knife", ADMFLAG_CUSTOM1);
	AddToTopMenu(g_h_menu, "cancelhalf", TopMenuObject_Item, MenuHandler, new_menu, "cancelhalf", ADMFLAG_CUSTOM1);
	AddToTopMenu(g_h_menu, "cancelmatch", TopMenuObject_Item, MenuHandler, new_menu, "cancelmatch", ADMFLAG_CUSTOM1);
	AddToTopMenu(g_h_menu, "forceallready", TopMenuObject_Item, MenuHandler, new_menu, "forceallready", ADMFLAG_CUSTOM1);
	AddToTopMenu(g_h_menu, "forceallunready", TopMenuObject_Item, MenuHandler, new_menu, "forceallunready", ADMFLAG_CUSTOM1);
	AddToTopMenu(g_h_menu, "toggleactive", TopMenuObject_Item, MenuHandler, new_menu, "toggleactive", ADMFLAG_CUSTOM1);
}

/* OnClientPutInServer */

public OnClientPutInServer(client)
{
	user_damage[client][0] = '\0';
	g_player_list[client] = PLAYER_DISC;
	g_cancel_list[client] = false;
	g_bInfoPanelOpen[client] = false;
	g_bSpawnProtected[client] = false;
	g_bAwaitingWarmupClass[client] = false;
	g_bSpawnedThisRound[client] = false;
	g_bJoinedMidRound[client] = false;
	g_iJoinClassRetry[client] = 0;
	g_hSpawnProtectionTimer[client] = INVALID_HANDLE;
	SDKHook(client, SDKHook_OnTakeDamage, Hook_OnTakeDamage);

}

/* OnClientDisconnect */

public OnClientDisconnect(client)
{
	RemoveSpawnProtection(client);
	g_player_list[client] = PLAYER_DISC;
	g_cancel_list[client] = false;
	g_bInfoPanelOpen[client] = false;
	g_bAwaitingWarmupClass[client] = false;
	g_bSpawnedThisRound[client] = false;
	g_bJoinedMidRound[client] = false;
	g_iJoinClassRetry[client] = 0;
	user_damage[client][0] = '\0';

	RefreshAllInfoPanels();

	LogPlayerStats(client);

	if (!IsActive(client, true))
	{
		return;
	}

}

/* OnClientCommand */

public Action:OnClientCommand(client, args)
{
	if (!IsActive(client, true))
	{
		return Plugin_Continue;
	}

	if (g_h_force_camera == INVALID_HANDLE)
	{
		g_h_force_camera = FindConVar("mp_forcecamera");
	}
	if (client > 0 && !IsFakeClient(client) && IsClientObserver(client) && GetClientTeam(client) > 1 && g_h_force_camera != INVALID_HANDLE && GetConVarInt(g_h_force_camera) == 1)
	{
		new String:arg[256];
		GetCmdArg(0, arg, sizeof(arg));
		if (StrEqual(arg, "spec_prev"))
		{
			if (GetNumAlive(GetClientTeam(client)) > 1)
			{
				SpecPrev(client);
			}
			return Plugin_Handled;
		}
		else if (StrEqual(arg, "spec_next"))
		{
			if (GetNumAlive(GetClientTeam(client)) > 1)
			{
				SpecNext(client);
			}
			return Plugin_Handled;
		}
	}
	return Plugin_Continue;
}

/* KillMatchStartTimers */

stock KillMatchStartTimers()
{
	if (g_hCountdownTimer != INVALID_HANDLE)
	{
		KillTimer(g_hCountdownTimer);
		g_hCountdownTimer = INVALID_HANDLE;
	}
	if (g_half_auto_timer != INVALID_HANDLE)
	{
		KillTimer(g_half_auto_timer);
		g_half_auto_timer = INVALID_HANDLE;
	}
	if (g_h_half_wait_timer != INVALID_HANDLE)
	{
		KillTimer(g_h_half_wait_timer);
		g_h_half_wait_timer = INVALID_HANDLE;
	}
	if (g_h_lo3_forward_timer != INVALID_HANDLE)
	{
		KillTimer(g_h_lo3_forward_timer);
		g_h_lo3_forward_timer = INVALID_HANDLE;
	}
	if (g_h_restore_scores_timer != INVALID_HANDLE)
	{
		KillTimer(g_h_restore_scores_timer);
		g_h_restore_scores_timer = INVALID_HANDLE;
	}
}

/* ResetMatch */

ResetMatch(bool:silent)
{
	if (g_match)
	{
		CallForwardSafe(g_f_on_reset_match);
		if (GetConVarBool(g_h_stats_enabled))
		{
			Log2Game("\"match_reset\"");
		}
		new String:end_config[128];
		GetConVarString(g_h_end_config, end_config, sizeof(end_config));
		ServerCommand("exec %s", end_config);
	}

	g_match = false;
	g_live = false;
	g_first_half = true;
	RemoveAllSpawnProtection();
	KillMatchStartTimers();
	g_should_restore_player_scores = false;
	g_bRound1MoneyShown = false;
	for (new i = 1; i <= MaxClients; i++)
	{
		g_saved_kills[i] = 0;
		g_saved_deaths[i] = 0;
		g_bInfoPanelOpen[i] = false;
		g_bJoinedMidRound[i] = false;
	}

	ResetMatchScores();
	ResetTeams();
	ToggleBombSites(false);

	if (g_bWarmupApplied)
	{
		g_bWarmupApplied = false;
	}
	else
	{
		ApplyWarmupSettings(true);
	}

	if (!silent)
	{
		WM_CPrintToChatAll("%t", "Match Reset Warmup");
	}
}

/* ResetHalf */

ResetHalf(bool:silent)
{
	if (g_match)
	{
		CallForwardSafe(g_f_on_reset_half);
		if (GetConVarBool(g_h_stats_enabled))
		{
			Log2Game("\"match_half_reset\"");
		}
	}

	g_live = false;
	g_t_money = false;
	g_t_score = false;
	g_t_knife = false;
	g_playing_out = false;
	KillMatchStartTimers();
	SetAllCancelled(false);
	ReadyChangeAll(false);
	ResetHalfScores();
	UpdateStatus();
	ToggleBombSites(false);

	if (GetConVarInt(g_h_ready_system) != 0)
	{
		ReadySystem(true);
		UpdateStatus();
	}
	else
	{
		ReadySystem(false);
	}

	if (!silent)
	{
		for (new x = 1; x <= 3; x++)
		{
			WM_CPrintToChatAll("%t", "Half Reset");
		}
		ServerCommand("mp_restartgame 1");

		ApplyWarmupSettings(true);
	}
}

/* ResetTeams */

ResetTeams()
{
	g_t_name = DEFAULT_T_NAME;
	g_ct_name = DEFAULT_CT_NAME;
	SetConVarStringHidden(g_h_t, DEFAULT_T_NAME);
	SetConVarStringHidden(g_h_ct, DEFAULT_CT_NAME);

	SyncScoreboardTeamNames();
}

/* ResetMatchScores */
ResetMatchScores()
{
	g_scores[SCORE_T][SCORE_FIRST_HALF] = 0;
	g_scores[SCORE_T][SCORE_SECOND_HALF] = 0;

	g_scores[SCORE_CT][SCORE_FIRST_HALF] = 0;
	g_scores[SCORE_CT][SCORE_SECOND_HALF] = 0;

	for (new i = 0; i <= g_overtime_count; i++)
	{
		g_scores_overtime[SCORE_T][i][SCORE_FIRST_HALF] = 0;
		g_scores_overtime[SCORE_T][i][SCORE_SECOND_HALF] = 0;

		g_scores_overtime[SCORE_CT][i][SCORE_FIRST_HALF] = 0;
		g_scores_overtime[SCORE_CT][i][SCORE_SECOND_HALF] = 0;
	}

	g_overtime = false;
	g_overtime_mode = 0;
	g_overtime_count = 0;
}

/* ResetHalfScores */

ResetHalfScores()
{
	if (!g_overtime)
	{
		if (g_first_half)
		{
			g_scores[SCORE_T][SCORE_FIRST_HALF] = 0;
			g_scores[SCORE_CT][SCORE_FIRST_HALF] = 0;
		}
		else
		{
			g_scores[SCORE_T][SCORE_SECOND_HALF] = 0;
			g_scores[SCORE_CT][SCORE_SECOND_HALF] = 0;
		}
	}
	else
	{
		if (g_first_half)
		{
			g_scores_overtime[SCORE_T][g_overtime_count][SCORE_FIRST_HALF] = 0;
			g_scores_overtime[SCORE_CT][g_overtime_count][SCORE_FIRST_HALF] = 0;
		}
		else
		{
			g_scores_overtime[SCORE_T][g_overtime_count][SCORE_SECOND_HALF] = 0;
			g_scores_overtime[SCORE_CT][g_overtime_count][SCORE_SECOND_HALF] = 0;
		}
	}
}

/* ReadyToggle */

public Action:ReadyToggle(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	if (IsLive(client, false) || g_t_knife)
	{
		return Plugin_Handled;
	}

	ReadyChangeAll(false);
	SetAllCancelled(false);

	if (!IsReadyEnabled(client, true))
	{

		if (GetConVarInt(g_h_ready_system) == 0)
		{
			return Plugin_Handled;
		}

		ReadySystem(true);
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Ready System Enabled");
		}
		else
		{
			WM_PrintToServer("%T", "Ready System Enabled", LANG_SERVER);
		}	
		CheckReady();
	}
	else
	{
		ReadySystem(false);
		if (client != 0)
		{
			WM_PrintToConsole(client, "%t", "Ready System Disabled");
		}
		else
		{
			WM_PrintToServer("%T", "Ready System Disabled", LANG_SERVER);
		}
	}

	LogAction(client, -1, "\"ready_toggle\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ActiveToggle */

public Action:ActiveToggle(client, args)
{
	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	if (GetConVarBool(g_h_active))
	{
		SetConVarBool(g_h_active, false);
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Set Inactive");
		}
		else
		{
			WM_PrintToServer("%T", "Set Inactive", LANG_SERVER);
		}
	}
	else
	{
		SetConVarBool(g_h_active, true);
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Set Active");
		}
		else
		{
			WM_PrintToServer("%T", "Set Active", LANG_SERVER);
		}
	}

	LogAction(client, -1, "\"active_toggle\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ChangeMinReady */

public Action:ChangeMinReady(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	new String:arg[128];
	new minready;

	if (GetCmdArgs() > 0)
	{
		GetCmdArg(1, arg, sizeof(arg));
		minready = StringToInt(arg);
		SetConVarInt(g_h_min_ready, minready);
		LogAction(client, -1, "\"set_min_ready\" (player \"%L\") (min_ready \"%d\")", client, minready);
	}
	else
	{
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Min Ready Query", GetConVarInt(g_h_min_ready));
		}
		else
		{
			WM_PrintToServer("%T", "Min Ready Query", LANG_SERVER, GetConVarInt(g_h_min_ready));
		}
	}

	return Plugin_Handled;
}

/* ChangeMaxRounds */

public Action:ChangeMaxRounds(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	new String:arg[128];
	new maxrounds;

	if (GetCmdArgs() > 0)
	{
		GetCmdArg(1, arg, sizeof(arg));
		maxrounds = StringToInt(arg);
		SetConVarInt(g_h_max_rounds, maxrounds);
		LogAction(client, -1, "\"set_max_rounds\" (player \"%L\") (max_rounds \"%d\")", client, maxrounds);
	}
	else
	{
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Max Rounds Query", GetConVarInt(g_h_max_rounds));
		}
		else
		{
			WM_PrintToServer("%T", "Max Rounds Query", LANG_SERVER, GetConVarInt(g_h_max_rounds));
		}
	}

	return Plugin_Handled;
}

/* ChangePassword */

public Action:ChangePassword(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	new String:new_password[128];

	if (GetCmdArgs() > 0)
	{
		GetCmdArg(1, new_password, sizeof(new_password));
		ServerCommand("sv_password \"%s\"", new_password);

		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Set Password", new_password);
		}
		else
		{
			WM_PrintToServer("%T", "Set Password", LANG_SERVER, new_password);
		}

		LogAction(client, -1, "\"set_password\" (player \"%L\")", client);
	}
	else
	{
		new String:passwd[128];
		new Handle:hSvPassword = FindConVar("sv_password");
		if (hSvPassword != INVALID_HANDLE)
		{
			GetConVarString(hSvPassword, passwd, sizeof(passwd));
		}
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Password Query", passwd);
		}
		else
		{
			WM_PrintToServer("%T", "Password Query", LANG_SERVER, passwd);
		}
	}

	return Plugin_Handled;
}

/* ReadyUp */

ReadyUp(client)
{
	if (!IsActive(client, false))
	{
		return;
	}

	if (!IsReadyEnabled(client, false))
	{
		return;
	}

	if (client == 0)
	{
		WM_PrintToServer("%T", "Console Ready", LANG_SERVER);
		return;
	}

	if (IsLive(client, false))
	{
		return;
	}

	if (g_player_list[client] != PLAYER_READY)
	{
		if (GetClientTeam(client) > 1)
		{
			ReadyServ(client, true, false);
		}
		else
		{
			WM_CPrintToChat(client, "%t", "Not on Team");
		}
	}
	else
	{
		WM_CPrintToChat(client, "%t", "Already Ready");
	}
}

/* ReadyDown */

ReadyDown(client)
{
	if (!IsActive(client, false))
	{
		return;
	}

	if (!IsReadyEnabled(client, false) || client == 0)
	{
		return;
	}

	if (IsLive(client, false))
	{
		return;
	}

	if (client == 0)
	{
		WM_PrintToServer("%T", "Console Not Ready", LANG_SERVER);
		return;
	}

	if (g_player_list[client] != PLAYER_UNREADY)
	{
		if (GetClientTeam(client) > 1)
		{
			ReadyServ(client, false, false);
		}
		else
		{
			WM_CPrintToChat(client, "%t", "Not on Team");
		}
	}
	else
	{
		WM_CPrintToChat(client, "%t", "Already Not Ready");
	}
}

/* ForceAllReady */

public Action:ForceAllReady(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	if (g_ready_enabled)
	{
		ReadyChangeAll(true);
		CheckReady();
		RefreshAllInfoPanels();

		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Forced Ready");
		}
		else
		{
			WM_PrintToConsole(client, "%T", "Forced Ready", LANG_SERVER);
		}

	}
	else
	{
		if (client != 0)
		{
			WM_PrintToConsole(client, "%T", "Forced Ready", LANG_SERVER);
		}
		else
		{
			WM_PrintToConsole(client, "%T", "Ready System Disabled2", LANG_SERVER);
		}
	}

	LogAction(client, -1, "\"force_all_ready\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ForceAllUnready */

public Action:ForceAllUnready(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	if (g_ready_enabled)
	{
		ReadyChangeAll(false);
		CheckReady();
		RefreshAllInfoPanels();

		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Forced Not Ready");
		}
		else
		{
			WM_PrintToServer("%T", "Forced Not Ready", LANG_SERVER);
		}

	}
	else
	{
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Ready System Disabled2");
		}
		else
		{
			WM_PrintToServer("%T", "Ready System Disabled2", LANG_SERVER);
		}
	}

	LogAction(client, -1, "\"force_all_unready\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ForceStart */

public Action:ForceStart(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	ResetHalf(true);
	SetAllCancelled(false);
	ReadySystem(false);
	LiveOn3(true);

	LogAction(client, -1, "\"force_start\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ForceEnd */

public Action:ForceEnd(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		Log2Game("\"force_end\"");
	}

	ReadyChangeAll(false);
	SetAllCancelled(false);
	ReadySystem(false);
	KillMatchStartTimers();

	CallForwardSafe(g_f_on_end_match);
	ResetMatch(true);

	LogAction(client, -1, "\"force_end\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ReadyOn */

public Action:ReadyOn(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	if (IsLive(client, false) || g_t_knife)
	{
		return Plugin_Handled;
	}

	if (GetConVarInt(g_h_ready_system) == 0)
	{
		return Plugin_Handled;
	}

	ReadyChangeAll(false);
	SetAllCancelled(false);

	ReadySystem(true);
	if (client != 0)
	{
		WM_PrintToConsole(client, "%t", "Ready System Enabled");
	}
	else
	{
		WM_PrintToServer("%T", "Ready System Enabled", LANG_SERVER);
	}
	CheckReady();

	LogAction(client, -1, "\"ready_on\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ReadyOff */

public Action:ReadyOff(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	if (IsLive(client, false))
	{
		return Plugin_Handled;
	}

	ReadyChangeAll(false);
	SetAllCancelled(false);

	if (IsReadyEnabled(client, true))
	{
		ReadySystem(false);
	}

	if (client != 0)
	{
		WM_PrintToConsole(client, "%t", "Ready System Disabled");
	}
	else
	{
		WM_PrintToServer("%T", "Ready System Disabled", LANG_SERVER);
	}

	LogAction(client, -1, "\"ready_off\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ConsoleScore */

public Action:ConsoleScore(client, args)
{
	if (g_match)
	{
		if (g_live)
		{
			if (client != 0)
			{
				WM_PrintToConsole(client, "%t:", "Match Is Live");
			}
			else
			{
				WM_PrintToServer("%T:", "Match Is Live", LANG_SERVER);
			}
		}
		if (client != 0)
		{
			WM_PrintToConsole(client, "%t", "Score Console", g_t_name, GetTScore(), g_ct_name, GetCTScore(), GetConVarInt(g_h_max_rounds));
		}
		else
		{
			WM_PrintToServer("%T", "Score Console", LANG_SERVER, g_t_name, GetTScore(), g_ct_name, GetCTScore(), GetConVarInt(g_h_max_rounds));
		}
		if (g_overtime)
		{
			if (client != 0)
			{
				WM_PrintToConsole(client, "%t", "Score Console Overtime", g_overtime_count + 1, g_t_name, GetTOTScore(), g_ct_name, GetCTOTScore(), GetConVarInt(g_h_overtime_mr));
			}
			else
			{
				WM_PrintToServer("%T", "Score Console Overtime", LANG_SERVER, g_overtime_count + 1, g_t_name, GetTOTScore(), g_ct_name, GetCTOTScore(), GetConVarInt(g_h_overtime_mr));
			}
		}
	}
	else
	{
		if (client != 0)
		{
			WM_PrintToConsole(client, "%t", "Match Not In Progress");
		}
		else
		{
			WM_PrintToServer("%T", "Match Not In Progress", LANG_SERVER);
		}
	}

	return Plugin_Handled;
}

/* ShowScore */

ShowScore(client)
{
	if (!IsActive(client, false))
	{
		return;
	}

	if (g_match)
	{
		if (!g_overtime)
		{
			DisplayScore(client, 0, true);
		}
		else
		{
			DisplayScore(client, 1, true);
		}
	}
	else
	{
		WM_CPrintToChat(client, "%t", "Match Not In Progress");
	}

	return;
}

/* DisplayScore */

DisplayScore(client, msgindex, bool:priv)
{
	if (!GetConVarBool(g_h_ingame_scores))
	{
		return;
	}

	if (msgindex == 0)
	{
		new String:score_msg[192];
		GetScoreMsg(client, score_msg, sizeof(score_msg), GetTScore(), GetCTScore());
		if (priv)
		{
			WM_CPrintToChat(client, "%s", score_msg);
		}
		else
		{
			WM_CPrintToChatAll("%s", score_msg);
		}
	}
	else if (msgindex == 1)
	{
		new String:score_msg[192];
		GetScoreMsg(client, score_msg, sizeof(score_msg), GetTOTTotalScore(), GetCTOTTotalScore());
		if (priv)
		{
			WM_CPrintToChat(client, "%t%s", "Score Overtime", score_msg);
		}
		else
		{
			WM_CPrintToChatAll("%t%s", "Score Overtime", score_msg);
		}
	}
	else if (msgindex == 2)
	{
		new String:score_msg[192];
		GetScoreMsg(client, score_msg, sizeof(score_msg), GetTTotalScore(), GetCTTotalScore());
		if (priv)
		{
			WM_CPrintToChat(client, "%t%s", "Score Overall", score_msg);
		}
		else
		{
			WM_CPrintToChatAll("%t%s", "Score Overall", score_msg);
		}
	}
}

/* GetScoreMsg */

public GetScoreMsg(client, String:result[], maxlen, t_score, ct_score)
{
	SetGlobalTransTarget(client);

	if (t_score > ct_score)
	{
		Format(result, maxlen, "%t", "T Winning", g_t_name, t_score, ct_score, g_ct_name);
	}
	else if (t_score == ct_score)
	{
		Format(result, maxlen, "%t", "Tied", g_t_name, t_score, ct_score, g_ct_name);
	}
	else
	{
		Format(result, maxlen, "%t", "CT Winning", g_ct_name, ct_score, t_score, g_t_name);
	}
}

/* ReadyInfoPriv */

ReadyInfoPriv(client)
{
	if (!IsActive(client, false))
	{
		return;
	}

	if (!IsReadyEnabled(client, false))
	{
		return;
	}

	if (client != 0 && !g_live)
	{
		g_cancel_list[client] = false;
		g_bInfoPanelOpen[client] = true;
		ShowInfo(client, true, true, 0);
	}
}

/* ResetSwitchCameraTimer */

ResetSwitchCameraTimer(client, bool:killTimer=true)
{
	if (killTimer && g_deathcam_delays[client] != INVALID_HANDLE)
	{
		KillTimer(g_deathcam_delays[client]);
	}
	g_deathcam_delays[client] = INVALID_HANDLE;
}

/* ResetSwitchCameraTimers */

ResetSwitchCameraTimers(bool:killTimer=true)
{
	for (new client = 1; client <= MaxClients; client++)
	{
		ResetSwitchCameraTimer(client, killTimer);
	}
}

/* Event_Round_Start */

public Event_Round_Start(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (g_bPendingHalftimeSwap)
	{
		g_bPendingHalftimeSwap = false;
		ExecutePendingHalftimeSwap();
	}

	if (g_live || g_t_knife)
	{
		RemoveAllSpawnProtection();
	}
	else
	{
		SyncScoreboard();
	}

	CreateTimer(3.0, Timer_SyncScoreboard, _, TIMER_FLAG_NO_MAPCHANGE);
	if (g_live && g_should_restore_player_scores)
	{
		RestorePlayerScores();
	}
	round_end = false;
	g_bRoundFreezeEnded = false;
	for (new i = 1; i <= MaxClients; i++)
	{
		g_bSpawnedThisRound[i] = (IsClientInGame(i) && IsPlayerAlive(i));
		g_bJoinedMidRound[i] = false;
	}
	ResetSwitchCameraTimers();
	CreateTimer(0.2, Timer_RoundStartLateJoinerRespawn, _, TIMER_FLAG_NO_MAPCHANGE);

	if (!IsActive(0, true)) return;

	if (GetConVarBool(g_h_stats_enabled))
	{
		new Handle:hFreezeTime = FindConVar("mp_freezetime");
		if (hFreezeTime != INVALID_HANDLE)
		{
			Log2Game("\"round_start\" (freezetime \"%d\")", GetConVarInt(hFreezeTime));
		}
	}

	CreateTimer(0.1, ShowDamage, false);
	g_planted = false;
	ResetClutchStats();

	if (!g_live)
	{
		if (!g_live && !g_match && !g_t_knife)
		{
			SyncScoreboard();
		}

		if (g_cleaner_timer == INVALID_HANDLE)
		{
			g_bCleanWeaponsDirty = true;
			g_cleaner_timer = CreateTimer(3.0, Timer_CleanWeapons, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
		}

		for (new iW = 1; iW <= MaxClients; iW++)
		{
			if (IsClientInGame(iW) && IsPlayerAlive(iW))
			{

				if (GetEntProp(iW, Prop_Send, "m_bHasDefuser"))
				{
					SetEntProp(iW, Prop_Send, "m_bHasDefuser", 0);
				}

				if (CaptainsFightActive() || g_t_knife)
				{
					SetEntData(iW, g_i_account, 0);
				}
				else
				{
					SetEntData(iW, g_i_account, GetConVarInt(g_h_mp_startmoney));
				}
			}
		}
	}

	if (!g_t_score) g_t_score = true;

	if (g_t_knife)
	{
		for (new iK = 1; iK <= MaxClients; iK++)
		{
			if (IsClientInGame(iK) && GetClientTeam(iK) > 1)
			{
				SetEntData(iK, g_i_account, 0);
				CS_StripButKnife(iK);
				if (GetConVarBool(g_h_knife_hegrenade)) GivePlayerItem(iK, "weapon_hegrenade");
				if (GetConVarInt(g_h_knife_flashbang) >= 1)
				{
					GivePlayerItem(iK, "weapon_flashbang");
					if (GetConVarInt(g_h_knife_flashbang) >= 2) GivePlayerItem(iK, "weapon_flashbang");
				}
				if (GetConVarBool(g_h_knife_smokegrenade)) GivePlayerItem(iK, "weapon_smokegrenade");
			}
		}
	}

	if (g_match && g_live && !g_t_knife && g_t_money && GetConVarBool(g_h_round_money) && g_i_account != -1)
	{
		g_bRound1MoneyShown = true;
		PrintAllTeamsMoney();
	}
}

stock PrintAllTeamsMoney()
{
	if (!GetConVarBool(g_h_round_money) || g_i_account == -1)
	{
		return;
	}

	new the_money[MAXPLAYERS + 1];
	new num_players = 0;

	for (new iP = 1; iP <= MaxClients; iP++)
	{
		if (IsClientInGame(iP) && !IsFakeClient(iP) && GetClientTeam(iP) > 1)
		{
			the_money[num_players] = iP;
			num_players++;
		}
	}

	SortCustom1D(the_money, num_players, SortMoney);

	new String:m_player_name[32];
	new String:m_player_money[10];

	for (new iR = 1; iR <= MaxClients; iR++)
	{
		if (!IsClientInGame(iR) || IsFakeClient(iR)) continue;

		if (GetClientTeam(iR) <= 1) continue;

		SetGlobalTransTarget(iR);
		CPrintToChat(iR, "%t", "Money Separator");

		for (new x = 0; x < num_players; x++)
		{
			if (GetClientTeam(iR) == GetClientTeam(the_money[x]))
			{
				GetClientName(the_money[x], m_player_name, sizeof(m_player_name));
				IntToMoney(GetEntData(the_money[x], g_i_account), m_player_money, sizeof(m_player_money));

				SetGlobalTransTarget(iR);
				CPrintToChat(iR, "%t", (GetClientTeam(the_money[x]) == 2) ? "Money Line T" : "Money Line CT", m_player_name, m_player_money, "");
			}
		}
	}
}

public Action:Timer_RoundStartLateJoinerRespawn(Handle:timer)
{
	new bool:isWarmup = (!g_live && !g_match && !g_t_knife);
	if (round_end || IsCaptainPhaseRunning() || (!isWarmup && g_bRoundFreezeEnded))
	{
		return Plugin_Stop;
	}

	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsClientSourceTV(i))
		{
			new bool:isBot = IsFakeClient(i);
			if (!isWarmup && isBot)
			{
				continue;
			}

			new team = GetClientTeam(i);
			if ((team == 2 || team == 3) && !IsPlayerAlive(i))
			{
				if (isWarmup && !isBot)
				{
					if (g_bAwaitingWarmupClass[i]
						|| (HasEntProp(i, Prop_Send, "m_iJoiningState") && GetEntProp(i, Prop_Send, "m_iJoiningState") != 0)
						|| (HasEntProp(i, Prop_Send, "m_iClass") && GetEntProp(i, Prop_Send, "m_iClass") == 0))
					{
						continue;
					}
				}
				if (HasEntProp(i, Prop_Send, "m_iClass"))
				{
					new classId = GetEntProp(i, Prop_Send, "m_iClass");
					if (classId <= 0 || classId > 4)
					{
						SetEntProp(i, Prop_Send, "m_iClass", 1);
					}
				}

				if (HasEntProp(i, Prop_Send, "m_iJoiningState"))
				{
					SetEntProp(i, Prop_Send, "m_iJoiningState", 0);
				}

				if (HasEntProp(i, Prop_Send, "m_hObserverTarget"))
				{
					SetEntPropEnt(i, Prop_Send, "m_hObserverTarget", -1);
				}
				if (HasEntProp(i, Prop_Send, "m_iObserverMode"))
				{
					SetEntProp(i, Prop_Send, "m_iObserverMode", 0);
				}
				if (HasEntProp(i, Prop_Send, "m_hRagdoll"))
				{
					new ragdoll = GetEntPropEnt(i, Prop_Send, "m_hRagdoll");
					if (ragdoll > 0 && IsValidEntity(ragdoll))
					{
						AcceptEntityInput(ragdoll, "Kill");
					}
					SetEntPropEnt(i, Prop_Send, "m_hRagdoll", -1);
				}

				ScheduleCloseSpectatorPanels(i);

				g_bSpawnedThisRound[i] = true;
				CS_RespawnPlayer(i);
			}
		}
	}
	return Plugin_Stop;
}

/* AskTeamMoney */

public Action:AskTeamMoney(client, args)
{
	ShowTeamMoney(client);
	return Plugin_Handled;
}

stock ShowTeamMoney(client)
{
	if (GetClientTeam(client) <= 1)
	{
		return;
	}

	new the_money[MAXPLAYERS + 1];
	new num_players;

	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			the_money[num_players] = i;
			num_players++;
		}
	}

	SortCustom1D(the_money, num_players, SortMoney);

	new String:player_name[32];
	new String:player_money[10];
	new String:has_weapon[2];
	new pri_weapon;

	SetGlobalTransTarget(client);

	CPrintToChat(client, "%t", "Money Separator");
	for (new x = 0; x < num_players; x++)
	{
		if (!IsClientInGame(the_money[x])) continue;
		GetClientName(the_money[x], player_name, sizeof(player_name));
		if (IsClientInGame(client) && !IsFakeClient(client) && GetClientTeam(client) == GetClientTeam(the_money[x]))
		{
			pri_weapon = GetPlayerWeaponSlot(the_money[x], 0);
			if (pri_weapon == -1)
			{
				has_weapon = ">";
			}
			else
			{
				has_weapon = "";
			}
			IntToMoney(GetEntData(the_money[x], g_i_account), player_money, sizeof(player_money));

			CPrintToChat(client, "%t", (GetClientTeam(the_money[x]) == 2) ? "Money Line T" : "Money Line CT", player_name, player_money, has_weapon);
		}
	}
}

/* Event_Round_End */

public Action:Event_Round_End(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!g_live && !g_match && !g_t_knife)
	{
		SyncScoreboard();
		return Plugin_Handled;
	}

	round_end = true;
	g_bRoundFreezeEnded = false;

	ResetSwitchCameraTimers();

	if (!IsActive(0, true))
	{
		return Plugin_Continue;
	}

	CreateTimer(0.1, ShowDamage, true);

	new winner = GetEventInt(event, "winner");

	if (GetConVarBool(g_h_stats_enabled))
	{
		for (new i = 1; i <= MaxClients; i++)
		{
			if (IsClientInGame(i) && GetClientTeam(i) == winner)
			{
				clutch_stats[i][CLUTCH_WON] = 1;
			}
			LogPlayerStats(i);
			LogClutchStats(i);
		}
		Log2Game("\"round_end\" (winner \"%d\") (reason \"%d\")", winner, GetEventInt(event, "reason"));
	}

	if (winner > 1 && g_t_score)
	{
		if (g_t_knife)
		{
			if (GetConVarBool(g_h_auto_knife) && ReadyWarmupShouldAutoEnable())
			{
				ReadyChangeAll(false);
				SetAllCancelled(false);
				ReadySystem(true);
			}
			if (GetConVarBool(g_h_stats_enabled))
			{
				if (winner == TERRORIST_TEAM)
				{
					Log2Game("\"knife_win\" (team \"%s\")", g_t_name);
				}
				else if (winner == COUNTER_TERRORIST_TEAM)
				{
					Log2Game("\"knife_win\" (team \"%s\")", g_ct_name);
				}
			}
			g_t_knife = false;
			g_t_had_knife = true;
			UpdateStatus();
		}

		if (!g_live)
		{
			return Plugin_Continue;
		}

		if (!g_t_money)
		{
			g_t_money = true;
		}

		AddScore(winner);
		CheckScores();
		UpdateStatus();
	}
	return Plugin_Continue;
}

/* OnGameFrame */

public OnGameFrame()
{
	if (!g_live && !g_match && !g_t_knife)
	{
		for (new t = 2; t <= 3; t++)
		{
			new ent = g_iTeamManager[t];
			if (ent <= MaxClients || !IsValidEntity(ent))
			{
				ent = -1;
				while ((ent = FindEntityByClassname(ent, "cs_team_manager")) != -1)
				{
					if (IsValidEntity(ent))
					{
						new teamNum = GetEntProp(ent, Prop_Send, "m_iTeamNum");
						if (teamNum >= 2 && teamNum <= 3)
						{
							g_iTeamManager[teamNum] = ent;
						}
					}
				}
				break;
			}
		}

		for (new t = 2; t <= 3; t++)
		{
			new ent = g_iTeamManager[t];
			if (ent > MaxClients && IsValidEntity(ent))
			{
				if (GetEntProp(ent, Prop_Send, "m_iScore") != 0)
				{
					SetEntProp(ent, Prop_Send, "m_iScore", 0);
				}
				if (HasEntProp(ent, Prop_Data, "m_iRoundsWon") && GetEntProp(ent, Prop_Data, "m_iRoundsWon") != 0)
				{
					SetEntProp(ent, Prop_Data, "m_iRoundsWon", 0);
				}
			}
		}
	}
}

/* Event_Round_Restart */

public Event_Round_Restart(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled) && !StrEqual(newVal, "0"))
	{
		for (new i = 1; i <= MaxClients; i++)
		{
			ResetPlayerStats(i);
			clutch_stats[i][CLUTCH_LAST] = 0;
			clutch_stats[i][CLUTCH_VERSUS] = 0;
			clutch_stats[i][CLUTCH_FRAGS] = 0;
			clutch_stats[i][CLUTCH_WON] = 0;
		}
		Log2Game("\"round_restart\" (delay \"%s\")", newVal);
	}
}

/* Event_Round_Freeze_End */

public Event_Round_Freeze_End(Handle:event, const String:name[], bool:dontBroadcast)
{
	g_bRoundFreezeEnded = true;

	if (!IsActive(0, true))
	{
		return;
	}

	SyncScoreboard();

	if (g_live && g_should_restore_player_scores)
	{
		RestorePlayerScores();
	}

	if ((!g_live && !g_match) || g_t_knife)
	{
		for (new i = 1; i <= MaxClients; i++)
		{
			if (IsClientInGame(i) && IsPlayerAlive(i))
			{
				SetEntProp(i, Prop_Send, "m_bHasDefuser", 0);

				new weapon = -1;
				while ((weapon = GetPlayerWeaponSlot(i, 3)) != -1)
				{
					RemovePlayerItem(i, weapon);
					AcceptEntityInput(weapon, "Kill");
				}
			}
		}
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		Log2Game("\"round_freeze_end\"");
	}
}

/* Event_Player_Spawn */

public Event_Player_Spawn(Handle:event, const String:name[], bool:dontBroadcast)
{
	new client = GetClientOfUserId(GetEventInt(event, "userid"));

	if (client <= 0 || client > MaxClients || !IsClientInGame(client)) return;

	new team = GetClientTeam(client);
	if (team <= 1) return;

	if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
	{
		SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", -1);
	}
	if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
	{
		SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
	}
	if (HasEntProp(client, Prop_Send, "m_hRagdoll"))
	{
		new ragdoll = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
		if (ragdoll > 0 && IsValidEntity(ragdoll))
		{
			AcceptEntityInput(ragdoll, "Kill");
		}
		SetEntPropEnt(client, Prop_Send, "m_hRagdoll", -1);
	}
	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
	}

	ScheduleCloseSpectatorPanels(client);

	g_bAwaitingWarmupClass[client] = false;

	if (CaptainsFightActive())
	{
		SetEntData(client, g_i_account, 0);
	}

	if (IsCaptainPhaseRunning())
	{
		g_bSpawnedThisRound[client] = true;
		return;
	}

	if (g_live || g_t_knife)
	{
		RemoveSpawnProtection(client);

		if (g_live && g_match && !g_t_knife && !IsCaptainPhaseRunning()
			&& ((g_bRoundFreezeEnded && !round_end && !g_bSpawnedThisRound[client]) || g_bJoinedMidRound[client]))
		{
			ForcePlayerSuicide(client);
			ScheduleCloseSpectatorPanels(client);
			WM_CPrintToChat(client, "{white}You joined mid-round. You will spawn at the start of the next round.");
			return;
		}

		g_bSpawnedThisRound[client] = true;
		g_bJoinedMidRound[client] = false;
		return;
	}

	g_bSpawnedThisRound[client] = true;
	GiveSpawnProtection(client);
}

/* Timer_StripC4 */

public Action:Timer_StripC4(Handle:timer, any:client)
{
	if (!g_live && IsClientInGame(client) && IsPlayerAlive(client) && GetClientTeam(client) == 2)
	{
		new iWeapon = GetPlayerWeaponSlot(client, 4);
		if (iWeapon != -1)
		{
			RemovePlayerItem(client, iWeapon);
			AcceptEntityInput(iWeapon, "Kill");
		}
	}
}

/* Event_Player_Blind */

public Event_Player_Blind(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new client = GetClientOfUserId(GetEventInt(event, "userid"));
		if (client > 0)
		{
			new String:log_string[256];
			CS_GetAdvLogString(client, log_string, sizeof(log_string));
			Log2Game("\"player_blind\" (player \"%s\") (duration \"%.2f\")", log_string, GetEntPropFloat(client, Prop_Send, "m_flFlashDuration"));
		}
	}
}

/* Event_Player_Hurt */

public Event_Player_Hurt(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new attacker = GetClientOfUserId(GetEventInt(event, "attacker"));
		new victim = GetClientOfUserId(GetEventInt(event, "userid"));
		new damage = GetEventInt(event, "dmg_health");
		new damage_armor = GetEventInt(event, "dmg_armor");
		new hitgroup = GetEventInt(event, "hitgroup");
		new String:weapon[64];
		GetEventString(event, "weapon", weapon, 64);

		if (attacker > 0)
		{
			new weapon_index = GetWeaponIndex(weapon);
			if (victim > 0)
			{
				GetClientWeapon(victim, last_weapon[victim], 64);
				ReplaceString(last_weapon[victim], 64, "weapon_", "");
				new String:attacker_log_string[256];
				new String:victim_log_string[256];
				CS_GetAdvLogString(attacker, attacker_log_string, sizeof(attacker_log_string));
				CS_GetAdvLogString(victim, victim_log_string, sizeof(victim_log_string));
				Log2Game("\"player_hurt\" (attacker \"%s\") (victim \"%s\") (weapon \"%s\") (damage \"%d\") (damage_armor \"%d\") (hitgroup \"%d\")", attacker_log_string, victim_log_string, weapon, damage, damage_armor, hitgroup);
			}
			if (weapon_index > -1)
			{
				weapon_stats[attacker][weapon_index][LOG_HIT_HITS]++;
				weapon_stats[attacker][weapon_index][LOG_HIT_DAMAGE] += damage;
				if (hitgroup < 8)
				{
					weapon_stats[attacker][weapon_index][hitgroup + LOG_HIT_OFFSET]++;
				}
			}
		}
	}
}

/* Event_Player_Death */

public Event_Player_Death(Handle:event, const String:name[], bool:dontBroadcast)
{
	new dead = GetClientOfUserId(GetEventInt(event, "userid"));
	if (dead > 0 && dead <= MaxClients)
	{
		RemoveSpawnProtection(dead);
	}
	if (!g_live && !g_match && !g_t_knife)
	{
		new bool:bSelectingClass = (dead > 0 && dead <= MaxClients && g_bAwaitingWarmupClass[dead]);
		if (!bSelectingClass && dead > 0 && dead <= MaxClients && IsClientInGame(dead))
		{
			if (HasEntProp(dead, Prop_Send, "m_iJoiningState") && GetEntProp(dead, Prop_Send, "m_iJoiningState") != 0)
			{
				bSelectingClass = true;
			}
			else if (HasEntProp(dead, Prop_Send, "m_iClass") && GetEntProp(dead, Prop_Send, "m_iClass") == 0)
			{
				bSelectingClass = true;
			}
		}

		if (!bSelectingClass && GetConVarBool(g_h_warmup_respawn) && dead > 0 && IsClientInGame(dead) && GetClientTeam(dead) > 1)
		{
			CreateTimer(0.5, Timer_WarmupRespawn, GetEventInt(event, "userid"));
		}
	}

	if (!IsActive(0, true))
	{
		return;
	}

	new attacker = GetClientOfUserId(GetEventInt(event, "attacker"));
	new victim = GetClientOfUserId(GetEventInt(event, "userid"));
	new bool:headshot = GetEventBool(event, "headshot");
	new String: weapon[64];
	GetEventString(event, "weapon", weapon, sizeof(weapon));

	if (GetConVarBool(g_h_stats_enabled))
	{
		if (attacker > 0 && victim > 0 && attacker != victim)
		{
			new String:attacker_log_string[256];
			new String:victim_log_string[256];
			CS_GetAdvLogString(attacker, attacker_log_string, sizeof(attacker_log_string));
			CS_GetAdvLogString(victim, victim_log_string, sizeof(victim_log_string));
			Log2Game("\"player_death\" (attacker \"%s\") (victim \"%s\") (weapon \"%s\") (headshot \"%d\")", attacker_log_string, victim_log_string, weapon, headshot);
		}

		if (victim > 0 && (victim == attacker || StrEqual(weapon, "worldspawn")))
		{
			new String:log_string[256];
			CS_GetAdvLogString(victim, log_string, sizeof(log_string));
			ReplaceString(weapon, sizeof(weapon), "worldspawn", "world");
			Log2Game("\"player_suicide\" (player \"%s\") (weapon \"%s\")", log_string, weapon);
		}
		if (victim > 0)
		{
			new weapon_index = GetWeaponIndex(weapon);
			if (attacker > 0)
			{
				new victim_team = GetClientTeam(victim);
				new attacker_team = GetClientTeam(attacker);
				if (weapon_index > -1)
				{
					weapon_stats[attacker][weapon_index][LOG_HIT_KILLS]++;
					if (headshot == true)
					{
						weapon_stats[attacker][weapon_index][LOG_HIT_HEADSHOTS]++;
					}
					if (attacker_team == victim_team)
					{
						weapon_stats[attacker][weapon_index][LOG_HIT_TEAMKILLS]++;
					}
				}
				new victim_num_alive = GetNumAlive(victim_team);
				new attacker_num_alive = GetNumAlive(attacker_team);
				if (victim_num_alive == 0)
				{
					clutch_stats[victim][CLUTCH_LAST] = 1;
					if (clutch_stats[victim][CLUTCH_VERSUS] == 0)
					{
						clutch_stats[victim][CLUTCH_VERSUS] = attacker_num_alive;
					}
				}
				if (attacker_num_alive == 1)
				{
					if (attacker_team != victim_team)
					{
						clutch_stats[attacker][CLUTCH_FRAGS]++;
						if (clutch_stats[attacker][CLUTCH_LAST] == 0)
						{
							clutch_stats[attacker][CLUTCH_VERSUS] = victim_num_alive + 1;
						}
						clutch_stats[attacker][CLUTCH_LAST] = 1;
					}
				}
			}
			new victim_weapon_index = GetWeaponIndex(last_weapon[victim]);
			if (victim_weapon_index > -1)
			{
				weapon_stats[victim][victim_weapon_index][LOG_HIT_DEATHS]++;
			}
		}
	}

	if (g_live)
	{
		if (g_h_fade_to_black == INVALID_HANDLE)
		{
			g_h_fade_to_black = FindConVar("mp_fadetoblack");
		}
		if (GetConVarBool(g_h_fade_to_black))
		{
			CreateTimer(6.0, SetSpecTimer, victim, TIMER_FLAG_NO_MAPCHANGE);
		}
	}

	if (!g_live && !g_match && !g_t_knife)
	{
		CreateTimer(0.0, RemoveRagdoll, victim, TIMER_FLAG_NO_MAPCHANGE);
	}
	else if (GetConVarBool(g_h_body_remove) && GetNumAlive(GetClientTeam(victim)) > 0)
	{
		CreateTimer(GetConVarFloat(g_h_body_delay), RemoveRagdoll, victim, TIMER_FLAG_NO_MAPCHANGE);
	}
}

/* Event_Player_Name */

public Event_Player_Name(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		new String:newname[32];
		GetEventString(event, "newname", newname, sizeof(newname));
		Log2Game("\"player_name\" (player \"%s\") (new_name \"%s\")", log_string, newname);
	}

	if (g_ready_enabled && !g_live)
	{
	}
}

/* Event_Player_Connect */

public Event_Player_Connect(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	new client = GetClientOfUserId(GetEventInt(event, "userid"));

	if (GetConVarBool(g_h_stats_enabled) && client != 0)
	{
		new String:log_string[256];
		CS_GetLogString(client, log_string, sizeof(log_string));
		new String:authip[32];
		GetEventString(event, "address", authip, sizeof(authip));
		Log2Game("\"player_connect\" (player \"%s\") (address \"%s\")", log_string, authip);
	}
}

/* Event_Player_Disc */

public Event_Player_Disc(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	new client = GetClientOfUserId(GetEventInt(event, "userid"));

	if (GetConVarBool(g_h_stats_enabled) && client != 0)
	{
		new String:log_string[256];
		CS_GetLogString(client, log_string, sizeof(log_string));
		new String:reason[128];
		GetEventString(event, "reason", reason, sizeof(reason));
		Log2Game("\"player_disconnect\" (player \"%s\") (reason \"%s\")", log_string, reason);
	}
}

/* Event_Player_Team */

public Event_Player_Team(Handle:event, const String:name[], bool:dontBroadcast)
{
	new client = GetClientOfUserId(GetEventInt(event, "userid"));
	new old_team = GetEventInt(event, "oldteam");
	new new_team = GetEventInt(event, "team");

	if (client > 0 && IsClientInGame(client))
	{
		if (old_team != new_team)
		{
			if (new_team > 1 && g_live && g_match && !g_t_knife && (g_bRoundFreezeEnded || round_end) && !IsCaptainPhaseRunning())
			{
				g_bJoinedMidRound[client] = true;
			}
			else if (new_team <= 1)
			{
				g_bJoinedMidRound[client] = false;
			}
		}

		if (old_team != new_team && !g_match && !g_live && !g_t_knife
			&& GetConVarBool(g_h_warmup_respawn) && new_team > 1)
		{
			if (!IsFakeClient(client))
			{
				g_bAwaitingWarmupClass[client] = true;
				if (HasEntProp(client, Prop_Send, "m_iClass"))
				{
					SetEntProp(client, Prop_Send, "m_iClass", 0);
				}
			}
			else
			{
				g_bAwaitingWarmupClass[client] = false;
				if (HasEntProp(client, Prop_Send, "m_iClass") && GetEntProp(client, Prop_Send, "m_iClass") == 0)
				{
					SetEntProp(client, Prop_Send, "m_iClass", 1);
				}
				CreateTimer(0.2, Timer_WarmupRespawn, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
			}
		}
		else if (old_team != new_team)
		{
			g_bAwaitingWarmupClass[client] = false;
		}

		if (new_team > 1)
		{
			if (!IsFakeClient(client) && g_player_list[client] != PLAYER_READY)
			{
				g_player_list[client] = PLAYER_UNREADY;
			}
		}
		else
		{
			if (!IsFakeClient(client))
			{
				g_player_list[client] = PLAYER_DISC;
			}
		}

		RefreshAllInfoPanels();
	}
}

/* Listener_JoinClass */

public Action:Listener_JoinClass(client, const String:command[], args)
{
	if (client > 0 && client <= MaxClients && IsClientInGame(client)
		&& !g_match && !g_live && !g_t_knife && GetConVarBool(g_h_warmup_respawn))
	{
		if (IsPlayerAlive(client))
		{
			return Plugin_Handled;
		}

		new classId = 1;
		if (args > 0)
		{
			decl String:classArg[8];
			GetCmdArg(1, classArg, sizeof(classArg));
			classId = StringToInt(classArg);
		}
		if (classId < 1 || classId > 4)
		{
			classId = 1;
		}
		if (HasEntProp(client, Prop_Send, "m_iClass"))
		{
			SetEntProp(client, Prop_Send, "m_iClass", classId);
		}
		g_bAwaitingWarmupClass[client] = false;

		g_iJoinClassRetry[client] = 0;
		RequestFrame(Frame_JoinClassRespawn, GetClientUserId(client));
	}

	return Plugin_Continue;
}

public Action:Timer_WarmupClassFallback(Handle:timer, any:userid)
{
	return Plugin_Stop;
}

public void Frame_JoinClassRespawn(any userid)
{
	new client = GetClientOfUserId(userid);
	if (client <= 0 || client > MaxClients || !IsClientInGame(client)) return;
	if (g_match || g_live || g_t_knife)
	{
		g_bAwaitingWarmupClass[client] = false;
		g_iJoinClassRetry[client] = 0;
		return;
	}
	if (IsPlayerAlive(client))
	{
		g_bAwaitingWarmupClass[client] = false;
		g_iJoinClassRetry[client] = 0;
		return;
	}
	if (GetClientTeam(client) <= 1)
	{
		g_bAwaitingWarmupClass[client] = false;
		g_iJoinClassRetry[client] = 0;
		return;
	}

	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
	}
	if (HasEntProp(client, Prop_Send, "m_iClass"))
	{
		new classVal = GetEntProp(client, Prop_Send, "m_iClass");
		if (classVal <= 0 || classVal > 4)
		{
			SetEntProp(client, Prop_Send, "m_iClass", 1);
		}
	}

	new Handle:kvClose = CreateKeyValues("data");
	ShowVGUIPanel(client, "class_ter", kvClose, false);
	ShowVGUIPanel(client, "class_ct", kvClose, false);
	CloseHandle(kvClose);

	if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
	{
		SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", -1);
	}
	if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
	{
		SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
	}
	if (HasEntProp(client, Prop_Send, "m_hRagdoll"))
	{
		new ragdoll = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
		if (ragdoll > 0 && IsValidEntity(ragdoll))
		{
			AcceptEntityInput(ragdoll, "Kill");
		}
		SetEntPropEnt(client, Prop_Send, "m_hRagdoll", -1);
	}
	if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
	{
		SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
	}

	ScheduleCloseSpectatorPanels(client);

	g_bAwaitingWarmupClass[client] = false;

	g_iJoinClassRetry[client] = 0;
	g_bAwaitingWarmupClass[client] = false;
	CS_RespawnPlayer(client);
	CreateTimer(0.3, Timer_SafeStrip, client, TIMER_FLAG_NO_MAPCHANGE);
	GiveSpawnProtection(client);

	return;
}

/* Event_Bomb_Exploded */

public Event_Bomb_Exploded(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	new client = GetClientOfUserId(GetEventInt(event, "userid"));

	if (client > 0 && !GetConVarBool(g_h_bomb_frags) && !round_end)
	{
		SetFrags(client, GetFrags(client) - 3);
	}
}

/* Event_Bomb_PickUp */

public Event_Bomb_PickUp(Handle:event, const String:name[], bool:dontBroadcast) {
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"bomb_pickup\" (player \"%s\")", log_string);
	}
}

/* Event_Bomb_Dropped */

public Event_Bomb_Dropped(Handle:event, const String:name[], bool:dontBroadcast) {
	if (!g_live || g_t_knife || CaptainsFightActive())
	{
		CreateTimer(0.5, Timer_KillDroppedBomb, _, TIMER_FLAG_NO_MAPCHANGE);
	}

	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"bomb_dropped\" (player \"%s\")", log_string);
	}
}


/* Timer_KillDroppedBomb */

public Action:Timer_KillDroppedBomb(Handle:timer)
{
	if (g_live && !g_t_knife && !CaptainsFightActive()) return Plugin_Stop;

	new ent = -1;
	while ((ent = FindEntityByClassname(ent, "weapon_c4")) != -1)
	{
		if (IsValidEntity(ent))
		{
			new owner = -1;
			if (HasEntProp(ent, Prop_Send, "m_hOwnerEntity"))
			{
				owner = GetEntPropEnt(ent, Prop_Send, "m_hOwnerEntity");
			}
			if (owner <= 0 || owner > MaxClients || !IsClientInGame(owner))
			{
				AcceptEntityInput(ent, "Kill");
			}
		}
	}
	return Plugin_Stop;
}

/* ToggleBombSites */

stock ToggleBombSites(bool:enable)
{
	new ent = -1;
	while ((ent = FindEntityByClassname(ent, "func_bomb_target")) != -1)
	{
		if (IsValidEntity(ent))
		{
			AcceptEntityInput(ent, enable ? "Enable" : "Disable");
		}
	}
}

/* Event_Bomb_Plant_Begin */

public Action:Event_Bomb_Plant_Begin(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!g_live || !g_match)
	{
		return Plugin_Handled;
	}

	if (!IsActive(0, true))
	{
		return Plugin_Continue;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"bomb_plant_begin\" (player \"%s\") (site \"%d\")", log_string, GetEventInt(event, "site"));
	}
	return Plugin_Continue;
}

/* Event_Bomb_Plant_Abort */

public Event_Bomb_Plant_Abort(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
		return;

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"bomb_plant_abort\" (player \"%s\") (site \"%d\")", log_string, GetEventInt(event, "site"));
	}
}

/* Event_Bomb_Planted */

public Event_Bomb_Planted(Handle:event, const String:name[], bool:dontBroadcast)
{

	if (!g_live)
	{
		new ent = -1;
		while ((ent = FindEntityByClassname(ent, "planted_c4")) != -1)
		{
			if (IsValidEntity(ent))
			{
				AcceptEntityInput(ent, "Kill");
			}
		}
		g_planted = false;
		return;
	}

	g_planted = true;

	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"bomb_planted\" (player \"%s\") (site \"%d\") (origin_x \"%d\") (origin_y \"%d\")", log_string, GetEventInt(event, "site"), GetEventInt(event, "posx"), GetEventInt(event, "posy"));
	}
}

/* Event_Bomb_Defuse_Begin */

public Event_Bomb_Defuse_Begin(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	new client = GetClientOfUserId(GetEventInt(event, "userid"));

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(client, log_string, sizeof(log_string));
		Log2Game("\"bomb_defuse_begin\" (player \"%s\") (kit \"%d\")", log_string, GetEventInt(event, "site"), GetEventBool(event, "haskit"));
	}
}

/* Event_Bomb_Defuse_Abort */

public Event_Bomb_Defuse_Abort(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"bomb_defuse_abort\" (player \"%s\")", log_string);
	}
}

/* Event_Bomb_Defused */

public Event_Bomb_Defused(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	new client = GetClientOfUserId(GetEventInt(event, "userid"));

	if (client > 0)
	{
		if (GetConVarBool(g_h_stats_enabled))
		{
			new String:log_string[256];
			CS_GetAdvLogString(client, log_string, sizeof(log_string));
			Log2Game("\"bomb_defused\" (player \"%s\") (site \"%d\")", log_string, GetEventInt(event, "site"));
		}

		if (!GetConVarBool(g_h_defuse_frags))
		{
			SetFrags(client, GetFrags(client) - 3);
		}
	}
}

/* Event_Weapon_Fire */

public Event_Weapon_Fire(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new client = GetClientOfUserId(GetEventInt(event, "userid"));
		if (client > 0)
		{
			new String: weapon[64];
			GetEventString(event, "weapon", weapon, 64);
			new weapon_index = GetWeaponIndex(weapon);
			if (weapon_index > -1)
			{
				weapon_stats[client][weapon_index][LOG_HIT_SHOTS]++;
			}
		}
	}
}

/* Event_Detonate_Flash */

public Event_Detonate_Flash(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"grenade_detonate\" (player \"%s\") (grenade \"flashbang\")", log_string);
	}
}

/* Event_Detonate_Smoke */

public Event_Detonate_Smoke(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"grenade_detonate\" (player \"%s\") (grenade \"smokegrenade\")", log_string);
	}
}

/* Event_Detonate_HeGrenade */

public Event_Detonate_HeGrenade(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(GetClientOfUserId(GetEventInt(event, "userid")), log_string, sizeof(log_string));
		Log2Game("\"grenade_detonate\" (player \"%s\") (grenade \"hegrenade\")", log_string);
	}
}

/* Event_Item_Pickup */

public Event_Item_Pickup(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (!IsActive(0, true))
	{
		return;
	}

	new client = GetClientOfUserId(GetEventInt(event, "userid"));
	if (client > 0 && IsClientInGame(client))
	{
		new String:item[64];
		GetEventString(event, "item", item, sizeof(item));

		if ((!g_live && !g_match) || g_t_knife)
		{
			if (StrContains(item, "hegren", false) != -1 || 
				/* StrContains */
				StrContains(item, "flash", false) != -1 || 
				/* StrContains */
				StrContains(item, "smoke", false) != -1)
			{
				new weapon = -1;
				while ((weapon = GetPlayerWeaponSlot(client, 3)) != -1)
				{
					RemovePlayerItem(client, weapon);
					AcceptEntityInput(weapon, "Kill");
				}
			}
			else if (StrContains(item, "defuser", false) != -1)
			{
				SetEntProp(client, Prop_Send, "m_bHasDefuser", 0);
			}
		}
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		CS_GetAdvLogString(client, log_string, sizeof(log_string));
		new String:item_log[64];
		GetEventString(event, "item", item_log, sizeof(item_log));
		Log2Game("\"item_pickup\" (player \"%s\") (item \"%s\")", log_string, item_log);
	}
}

/* AddScore */

AddScore(team)
{
	if (!g_overtime)
	{
		if (team == TERRORIST_TEAM)
		{
			if (g_first_half)
			{
				g_scores[SCORE_T][SCORE_FIRST_HALF]++;
			}
			else
			{
				g_scores[SCORE_T][SCORE_SECOND_HALF]++;
			}
		}

		if (team == COUNTER_TERRORIST_TEAM)
		{
			if (g_first_half)
			{
				g_scores[SCORE_CT][SCORE_FIRST_HALF]++;
			}
			else
			{
				g_scores[SCORE_CT][SCORE_SECOND_HALF]++;
			}
		}
	}
	else
	{
		if (team == TERRORIST_TEAM)
		{
			if (g_first_half)
			{
				g_scores_overtime[SCORE_T][g_overtime_count][SCORE_FIRST_HALF]++;
			}
			else
			{
				g_scores_overtime[SCORE_T][g_overtime_count][SCORE_SECOND_HALF]++;
			}
		}

		if (team == COUNTER_TERRORIST_TEAM)
		{
			if (g_first_half)
			{
				g_scores_overtime[SCORE_CT][g_overtime_count][SCORE_FIRST_HALF]++;
			}
			else
			{
				g_scores_overtime[SCORE_CT][g_overtime_count][SCORE_SECOND_HALF]++;
			}
		}
	}

	if (GetConVarBool(g_h_stats_enabled))
	{
		Log2Game("\"score_update\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
	}

	SetConVarIntHidden(g_h_t_score, GetTTotalScore());
	SetConVarIntHidden(g_h_ct_score, GetCTTotalScore());

	SyncScoreboard();
}

/* CheckScores */

CheckScores()
{
	if (!g_live || GetConVarInt(g_h_max_rounds) < 1)
	{
		return;
	}

	if (GetConVarInt(g_h_score_mode) == 1)
	{
		if (!g_overtime)
		{
			if (GetScore() == GetConVarInt(g_h_max_rounds))
			{
				if (!g_first_half)
				{
					return;
				}
				if (GetConVarBool(g_h_stats_enabled))
				{
					Log2Game("\"half_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
				}
				DisplayScore(0, 0, false);

				g_live = false;

				if (!GetConVarBool(g_h_auto_swap))
				{
					WM_CPrintToChatAll("%t", "Half Time");
					ApplyBreakWarmupSettings();
				}
				else
				{
					ExecuteHalftimeSwap();
					return;
				}

				SavePlayerScores();    
				g_t_money = false;
				g_first_half = false;
				SetAllCancelled(false);
				ReadyChangeAll(false);
				SwitchScores();

				SwitchTeamNames();

				StartSecondHalf();
			}
			else if (GetTScore() == GetConVarInt(g_h_max_rounds) && GetCTScore() == GetConVarInt(g_h_max_rounds))
			{
				if (GetConVarInt(g_h_overtime) == 1)
				{
					if (GetConVarBool(g_h_stats_enabled))
					{
						Log2Game("\"over_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
					}
					DisplayScore(0, 0, false);
					WM_CPrintToChatAll("%t", "Over Time", GetConVarInt(g_h_overtime_mr));
					g_live = false;
					g_t_money = false;
					g_overtime = true;
					g_overtime_mode = 1;
					g_first_half = true;
					CallForwardSafe(g_f_on_half_time);
					SetAllCancelled(false);
					ReadyChangeAll(false);
					SavePlayerScores();    

					ApplyBreakWarmupSettings();
					if (!g_ready_enabled)
					{
						if (g_half_auto_timer != INVALID_HANDLE) KillTimer(g_half_auto_timer);
						g_half_auto_timer = CreateTimer(3.0, Timer_AutoLiveOn3, _, TIMER_FLAG_NO_MAPCHANGE);
					}
				}
				else if (GetConVarInt(g_h_overtime) == 2)
				{
					if (GetConVarBool(g_h_stats_enabled))
					{
						Log2Game("\"over_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
					}
					DisplayScore(0, 0, false);
					WM_CPrintToChatAll("%t", "Over Time Sudden Death");
					g_live = false;
					g_t_money = false;
					g_overtime = true;
					g_overtime_mode = 2;
					g_first_half = true;
					CallForwardSafe(g_f_on_half_time);
					SavePlayerScores();    

					SetAllCancelled(false);
					ReadyChangeAll(false);

					ApplyBreakWarmupSettings();
					if (!g_ready_enabled)
					{
						if (g_half_auto_timer != INVALID_HANDLE) KillTimer(g_half_auto_timer);
						g_half_auto_timer = CreateTimer(3.0, Timer_AutoLiveOn3, _, TIMER_FLAG_NO_MAPCHANGE);
					}
				}
				else
				{
					CallForwardSafe(g_f_on_end_match);
					if (GetConVarBool(g_h_stats_enabled))
					{
						Log2Game("\"full_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
					}
					if (GetConVarBool(g_h_prefix_logs))
					{
						RenameLogs();
					}
					DisplayScore(0, 0, false);
					if (GetConVarBool(g_h_auto_kick_team))
					{

					}
					WM_CPrintToChatAll("%t", "Full Time");
					CreateTimer(GetConVarFloat(g_h_endmatch_ms_delay), Timer_DelayedEndMatch, _);
				}
			}
			else if (GetScore() == GetConVarInt(g_h_max_rounds) * 2)
			{
				CallForwardSafe(g_f_on_end_match);
				if (GetConVarBool(g_h_stats_enabled))
				{
					Log2Game("\"full_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
				}
				if (GetConVarBool(g_h_prefix_logs))
				{
					RenameLogs();
				}
				DisplayScore(0, 0, false);
				WM_CPrintToChatAll("%t", "Full Time");
				if (GetConVarBool(g_h_auto_kick_team))
				{

				}
				CreateTimer(GetConVarFloat(g_h_endmatch_ms_delay), Timer_DelayedEndMatch, _);
			}
			else if (!g_playing_out && (GetTScore() == GetConVarInt(g_h_max_rounds) + 1 || GetCTScore() == GetConVarInt(g_h_max_rounds) + 1))
			{
				DisplayScore(0, 0, false);
				WM_CPrintToChatAll("%t", "Full Time");

				if (!GetConVarBool(g_h_play_out))
				{
					CallForwardSafe(g_f_on_end_match);
					if (GetConVarBool(g_h_stats_enabled))
					{
						Log2Game("\"full_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
					}
					if (GetConVarBool(g_h_prefix_logs))
					{
						RenameLogs();
					}
					if (GetConVarBool(g_h_auto_kick_team))
					{

					}
					CreateTimer(GetConVarFloat(g_h_endmatch_ms_delay), Timer_DelayedEndMatch, _);
				}
				else
				{
					if (GetConVarBool(g_h_stats_enabled))
					{
						Log2Game("\"full_time_playing_out\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
					}
					g_playing_out = true;
					WM_CPrintToChatAll("%t", "Playing Out Notice", (GetConVarInt(g_h_max_rounds) * 2));
				}
			}
			else
			{
				DisplayScore(0, 0, false);
			}
		}
		else
		{
			if (GetOTScore() == GetConVarInt(g_h_overtime_mr))
			{
				if (!g_first_half)
				{
					return;
				}
				if (GetConVarBool(g_h_stats_enabled))
				{
					Log2Game("\"over_half_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
				}
				DisplayScore(0, 1, false);

				g_live = false;

				if (!GetConVarBool(g_h_auto_swap))
				{
					WM_CPrintToChatAll("%t", "Half Time");
					ApplyBreakWarmupSettings();
				}
				else
				{
					ExecuteHalftimeSwap();
					return;
				}

				SavePlayerScores();    
				g_t_money = false;
				g_first_half = false;
				SetAllCancelled(false);
				ReadyChangeAll(false);
				SwitchScores();

				SwitchTeamNames();

				StartSecondHalf();
			}
			else if (GetTOTScore() == GetConVarInt(g_h_overtime_mr) && GetCTOTScore() == GetConVarInt(g_h_overtime_mr))
			{
				if (g_overtime_mode == 1)
				{
					if (GetConVarBool(g_h_stats_enabled))
						Log2Game("\"over_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
					CallForwardSafe(g_f_on_half_time);
					DisplayScore(0, 1, false);
					WM_CPrintToChatAll("%t", "Over Time", GetConVarInt(g_h_overtime_mr));
					g_live = false;
					g_t_money = false;
					if (g_overtime_count < 255) g_overtime_count++;
					g_first_half = true;
					SetAllCancelled(false);
					ReadyChangeAll(false);
					SavePlayerScores();    

					ApplyBreakWarmupSettings();
					if (!g_ready_enabled)
					{
						if (g_half_auto_timer != INVALID_HANDLE) KillTimer(g_half_auto_timer);
						g_half_auto_timer = CreateTimer(3.0, Timer_AutoLiveOn3, _, TIMER_FLAG_NO_MAPCHANGE);
					}

					return;
				}
				else if (g_overtime_mode == 2)
				{
					CallForwardSafe(g_f_on_end_match);
					if (GetConVarBool(g_h_auto_kick_team))
					{

					}
					if (GetConVarBool(g_h_stats_enabled))
					{
						Log2Game("\"over_full_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
					}
					if (GetConVarBool(g_h_prefix_logs))
					{
						RenameLogs();
					}
					DisplayScore(0, 2, false);
					WM_CPrintToChatAll("%t", "Full Time");
					CreateTimer(GetConVarFloat(g_h_endmatch_ms_delay), Timer_DelayedEndMatch, _);
					return;
				}
			}
			else if (GetTOTScore() == GetConVarInt(g_h_overtime_mr) + 1 || GetCTOTScore() == GetConVarInt(g_h_overtime_mr) + 1)
			{
				CallForwardSafe(g_f_on_end_match);
				if (GetConVarBool(g_h_auto_kick_team))
				{

				}
				if (GetConVarBool(g_h_stats_enabled))
				{
					Log2Game("\"over_full_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
				}
				if (GetConVarBool(g_h_prefix_logs))
				{
					RenameLogs();
				}
				DisplayScore(0, 2, false);
				WM_CPrintToChatAll("%t", "Full Time");
				CreateTimer(GetConVarFloat(g_h_endmatch_ms_delay), Timer_DelayedEndMatch, _);
				return;
			}
			else
			{
				DisplayScore(0, 1, false);
			}
		}
	}
	else
	{
		if (g_first_half && GetConVarBool(g_h_auto_swap) && (GetTScore() == RoundToFloor(GetConVarFloat(g_h_max_rounds) / 2) || GetCTScore() == RoundToFloor(GetConVarFloat(g_h_max_rounds) / 2)))
		{
			if (GetConVarBool(g_h_stats_enabled))
			{
				Log2Game("\"half_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
			}
			DisplayScore(0, 0, false);

			g_live = false;

			if (!GetConVarBool(g_h_auto_swap))
			{
				WM_CPrintToChatAll("%t", "Half Time");
				ApplyBreakWarmupSettings();
			}
			else
				{
					ExecuteHalftimeSwap();
					return;
				}

			SavePlayerScores();    
			g_t_money = false;
			g_first_half = false;
			SetAllCancelled(false);
			ReadyChangeAll(false);
			SwitchScores();

			SwitchTeamNames();

			StartSecondHalf();
		}
		else if (GetTScore() == GetConVarInt(g_h_max_rounds) || GetCTScore() == GetConVarInt(g_h_max_rounds))
		{
			CallForwardSafe(g_f_on_end_match);
			if (GetConVarBool(g_h_stats_enabled))
			{
				Log2Game("\"full_time\" \"%s\" \"%d\" \"%s\" \"%d\"", g_t_name, GetTTotalScore(), g_ct_name, GetCTTotalScore());
			}
			if (GetConVarBool(g_h_prefix_logs))
			{
				RenameLogs();
			}
			DisplayScore(0, 0, false);
			if (GetConVarBool(g_h_auto_kick_team))
			{

			}
			WM_CPrintToChatAll("%t", "Full Time");
			CreateTimer(GetConVarFloat(g_h_endmatch_ms_delay), Timer_DelayedEndMatch, _);
		}
		else
		{
			DisplayScore(0, 0, false);
		}
	}
}

/* ClearAllRagdolls */

stock ClearAllRagdolls()
{
	new ent = -1;
	while ((ent = FindEntityByClassname(ent, "cs_ragdoll")) != -1)
	{
		if (IsValidEntity(ent))
		{
			AcceptEntityInput(ent, "Kill");
		}
	}

	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i))
		{
			new ragdoll = GetEntPropEnt(i, Prop_Send, "m_hRagdoll");
			if (ragdoll > 0 && IsValidEntity(ragdoll))
			{
				AcceptEntityInput(ragdoll, "Kill");
			}
			SetEntPropEnt(i, Prop_Send, "m_hRagdoll", -1);
		}
	}
}

/* ExecuteHalftimeSwap */

stock ExecuteHalftimeSwap()
{
	WM_CPrintToChatAll("%t", "Half Time Auto Swap");
	ApplyBreakWarmupSettings();
	g_bPendingHalftimeSwap = true;
}

/* ExecutePendingHalftimeSwap */

stock ExecutePendingHalftimeSwap()
{
	if (g_live)
	{
		return;
	}

	ClearAllRagdolls();
	CleanGroundWeapons();

	SavePlayerScores();
	g_t_money = false;
	g_first_half = false;
	SetAllCancelled(false);
	ReadyChangeAll(false);
	SwitchScores();
	SwitchTeamNames();

	CallForwardSafe(g_f_on_half_swap_starting);
	CS_SwapTeamsChoice();
	CallForwardSafe(g_f_on_half_swap);
	CreateTimer(1.0, Timer_SyncScoreboard, _, TIMER_FLAG_NO_MAPCHANGE);
	CreateTimer(1.5, Timer_FireHalfTimeForward, _, TIMER_FLAG_NO_MAPCHANGE);

	StartSecondHalf();

	if (!ReadyModeHalftimeWaits() && GetConVarBool(g_h_half_auto_live))
	{
		if (g_h_half_wait_timer != INVALID_HANDLE)
		{
			KillTimer(g_h_half_wait_timer);
		}
		g_half_wait_ticks = 0;
		g_h_half_wait_timer = CreateTimer(1.0, Timer_HalfWaitChosen, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
	}
}

/* CleanGroundWeapons */

stock CleanGroundWeapons()
{
	new max_ents = GetMaxEntities();
	decl String:clsname[64];

	for (new ent = MaxClients + 1; ent <= max_ents; ent++)
	{
		if (IsValidEdict(ent))
		{
			GetEdictClassname(ent, clsname, sizeof(clsname));

			if (StrContains(clsname, "weapon_") == 0 || StrContains(clsname, "item_") == 0)
			{
				if (StrEqual(clsname, "weapon_c4", false))
				{
					continue;
				}
				if (HasEntProp(ent, Prop_Send, "m_hOwnerEntity") && GetEntPropEnt(ent, Prop_Send, "m_hOwnerEntity") == -1)
				{
					if (HasEntProp(ent, Prop_Data, "m_iHammerID") && GetEntProp(ent, Prop_Data, "m_iHammerID") > 0)
					{
						continue;
					}

					RemoveEdict(ent);
				}
			}
		}
	}
}

/* GetScore */

GetScore()
{
	return GetTScore() + GetCTScore();
}

/* GetTScore */

GetTScore()
{
	return g_scores[SCORE_T][SCORE_FIRST_HALF] + g_scores[SCORE_T][SCORE_SECOND_HALF];
}

/* GetCTScore */

GetCTScore()
{
	return g_scores[SCORE_CT][SCORE_FIRST_HALF] + g_scores[SCORE_CT][SCORE_SECOND_HALF];
}

/* GetOTScore */

GetOTScore()
{
	return GetTOTScore() + GetCTOTScore();
}

/* GetTOTScore */

GetTOTScore()
{
	return g_scores_overtime[SCORE_T][g_overtime_count][SCORE_FIRST_HALF] + g_scores_overtime[SCORE_T][g_overtime_count][SCORE_SECOND_HALF];
}

/* GetCTOTScore */

GetCTOTScore()
{	
	return g_scores_overtime[SCORE_CT][g_overtime_count][SCORE_FIRST_HALF] + g_scores_overtime[SCORE_CT][g_overtime_count][SCORE_SECOND_HALF];
}

/* GetTOTTotalScore */

GetTOTTotalScore()
{
	new result;
	for (new i = 0; i <= g_overtime_count; i++)
	{
		result += g_scores_overtime[SCORE_T][i][SCORE_FIRST_HALF] + g_scores_overtime[SCORE_T][i][SCORE_SECOND_HALF];
	}
	return result;
}

/* GetCTOTTotalScore */

GetCTOTTotalScore()
{
	new result;
	for (new i = 0; i <= g_overtime_count; i++)
	{
		result += g_scores_overtime[SCORE_CT][i][SCORE_FIRST_HALF] + g_scores_overtime[SCORE_CT][i][SCORE_SECOND_HALF];
	}
	return result;
}

/* GetTTotalScore */
GetTTotalScore()
{
	new result;
	result = GetTScore();
	for (new i = 0; i <= g_overtime_count; i++)
	{
		result += g_scores_overtime[SCORE_T][i][SCORE_FIRST_HALF] + g_scores_overtime[SCORE_T][i][SCORE_SECOND_HALF];
	}
	return result;
}

/* GetCTTotalScore */

GetCTTotalScore()
{
	new result;
	result = GetCTScore();
	for (new i = 0; i <= g_overtime_count; i++)
	{
		result += g_scores_overtime[SCORE_CT][i][SCORE_FIRST_HALF] + g_scores_overtime[SCORE_CT][i][SCORE_SECOND_HALF];
	}
	return result;
}

/* SortMoney */

public SortMoney(elem1, elem2, const array[], Handle:hndl)
{
	if (!IsClientInGame(elem1) || !IsClientInGame(elem2)) return 0;
	new money1 = GetEntData(elem1, g_i_account);
	new money2 = GetEntData(elem2, g_i_account);

	if (money1 > money2)
	{
		return -1;
	}
	else if (money1 == money2)
	{
		return 0;
	}
	else
	{
		return 1;
	}
}

/* ReadyServ */

ReadyServ(client, bool:ready, bool:silent)
{
	new String:log_string[256];
	CS_GetLogString(client, log_string, sizeof(log_string));

	new String:player_name[32];
	GetClientName(client, player_name, sizeof(player_name));

	if (ready)
	{
		if (GetConVarBool(g_h_stats_enabled) && g_player_list[client] == PLAYER_UNREADY)
		{
			Log2Game("\"player_ready\" \"%s\"", log_string);
		}
		g_player_list[client] = PLAYER_READY;

		if (!silent)
		{
			WM_CPrintToChatAll("%t", "Ready", player_name);
		}

		CallForwardSafe2(g_f_on_player_ready, client, true);
	}
	else
	{
		if (GetConVarBool(g_h_stats_enabled) && g_player_list[client] == PLAYER_READY)
		{
			Log2Game("\"player_unready\" \"%s\"", log_string);
		}
		g_player_list[client] = PLAYER_UNREADY;

		if (!silent)
		{
			WM_CPrintToChatAll("%t", "Not Ready", player_name);
		}

		CallForwardSafe2(g_f_on_player_ready, client, false);
	}

	CheckReady();
	RefreshAllInfoPanels();
}

stock bool:CaptainsManagerActive()
{
	new Handle:hCaptains = FindConVar("wm_captains_enable");
	if (hCaptains == INVALID_HANDLE)
	{
		return false;
	}
	return GetConVarBool(hCaptains);
}

stock bool:CaptainsFightActive()
{
	if (g_h_captains_fight_active == INVALID_HANDLE)
	{
		g_h_captains_fight_active = FindConVar("wm_captains_fight_active");
	}

	return g_h_captains_fight_active != INVALID_HANDLE && GetConVarBool(g_h_captains_fight_active);
}

stock bool:IsCaptainPhaseRunning()
{
	new Handle:hStatus = FindConVar("wm_captain_status");
	if (hStatus != INVALID_HANDLE)
	{
		new status = GetConVarInt(hStatus);
		if (status >= 1 && status <= 8)
		{
			return true;
		}
	}
	return CaptainsFightActive();
}

public OnCaptainsFightActiveChange(Handle:convar, const String:oldValue[], const String:newValue[])
{
	if (g_i_account == -1 || g_h_mp_startmoney == INVALID_HANDLE)
	{
		return;
	}

	new money = (StringToInt(newValue) || g_t_knife) ? 0 : GetConVarInt(g_h_mp_startmoney);
	for (new client = 1; client <= MaxClients; client++)
	{
		if (IsClientInGame(client) && IsPlayerAlive(client))
		{
			SetEntData(client, g_i_account, money);
		}
	}
}

/* CheckReady */

CheckReady()
{
	if (g_t_knife)
	{
		return;
	}

	if (CaptainsManagerActive())
	{
		return;
	}

	if ((GetConVarBool(g_h_req_names) && (StrEqual(g_t_name, DEFAULT_T_NAME, false) || StrEqual(g_ct_name, DEFAULT_CT_NAME, false))) && (!GetConVarBool(g_h_auto_knife) || g_t_had_knife))
	{
		return;
	}

	new ready_num;
	new human_ready;
	for (new i = 1; i <= MaxClients; i++)
	{
		if (!IsClientInGame(i))
		{
			continue;
		}

		if (IsFakeClient(i))
		{
			continue;
		}
		else if (g_player_list[i] == PLAYER_READY)
		{
			ready_num++;
			human_ready++;
		}
	}

	if (g_ready_enabled && !g_live && human_ready > 0 && (ready_num >= GetConVarInt(g_h_min_ready) || GetConVarInt(g_h_min_ready) == 0))
	{
		if (!g_t_had_knife && !g_match && GetConVarBool(g_h_auto_knife))
		{
			SetAllCancelled(false);
			ReadySystem(false);
			KnifeOn3(0, 0);
			return;
		}
		g_t_money = false;
		SetAllCancelled(false);
		ReadySystem(false);
		LiveOn3(true);
	}
}

/* LiveOn3 */

	LiveOn3(bool:e_war)
{
	RemoveAllSpawnProtection();
	g_bRoundFreezeEnded = false;
	round_end = false;
	g_bRound1MoneyShown = false;
	for (new i = 1; i <= MaxClients; i++)
	{
		g_bSpawnedThisRound[i] = false;
		g_bJoinedMidRound[i] = false;
	}
	KillMatchStartTimers();

	CallForwardSafe(g_f_on_live_starting);   
	g_bPendingEWar = e_war;
	g_iCountdown = 5;

	g_hCountdownTimer = CreateTimer(1.0, Timer_Countdown, _, TIMER_REPEAT);
}

/* ExecuteLiveOn3 */

ExecuteLiveOn3(bool:e_war)
{
	RemoveAllSpawnProtection();
	g_bRoundFreezeEnded = false;
	round_end = false;
	g_bRound1MoneyShown = false;
	KillMatchStartTimers();
	for (new i = 1; i <= MaxClients; i++)
	{
		g_bSpawnedThisRound[i] = false;
		g_bJoinedMidRound[i] = false;
	}

	for (new i = 1; i <= MaxClients; i++)
	{
		g_bInfoPanelOpen[i] = false;
	}

	ServerCommand("sv_alltalk 0");
	ToggleBombSites(true);

	g_t_score = false;
	g_t_money = false;

	new String:match_config[64];
	GetConVarString(g_h_match_config, match_config, sizeof(match_config));

	new String:live_config[64];
	GetConVarString(g_h_live_config, live_config, sizeof(live_config));

	if (e_war && !StrEqual(match_config, ""))
	{
		ServerCommand("exec %s", match_config);
	}

	if (g_overtime)
	{
		ServerCommand("mp_startmoney %d", GetConVarInt(g_h_overtime_money));
	}

	if (!g_match)
	{


		new String:date[32];
		FormatTime(date, sizeof(date), "%Y-%m-%d-%H%M");

		new String:t_name[64];
		new String:ct_name[64];
		t_name = g_t_name;
		ct_name = g_ct_name;
		StripFilename(t_name, sizeof(t_name));
		StripFilename(ct_name, sizeof(ct_name));
		StringToLower(t_name, sizeof(t_name));
		StringToLower(ct_name, sizeof(ct_name));
		if (!StrEqual(g_t_name, DEFAULT_T_NAME, false) || !StrEqual(g_ct_name, DEFAULT_CT_NAME, false))
		{
			Format(g_log_filename, sizeof(g_log_filename), "%s-%s-%s-vs-%s", date, g_map, t_name, ct_name);
		}
		else
		{
			Format(g_log_filename, sizeof(g_log_filename), "%s-%s", date, g_map);
		}

		new String:save_dir[128];
		GetConVarString(g_h_save_file_dir, save_dir, sizeof(save_dir));

		new String:full_dir_path[256];
		Format(full_dir_path, sizeof(full_dir_path), "%s", save_dir);

		if (!DirExists(full_dir_path))
		{
			CreateDirectory(full_dir_path, 511);
		}

		new String:file_prefix[2];
		if (GetConVarBool(g_h_prefix_logs))
		{
			file_prefix = "_";
		}

		if (GetConVarBool(g_h_auto_record))
		{
			ServerCommand("tv_stoprecord");

			if (DirExists(full_dir_path))
			{
				ServerCommand("tv_record \"%s/%s%s.dem\"", save_dir, file_prefix, g_log_filename);
				g_log_warmod_dir = true;
			}
			else
			{
				ServerCommand("tv_record \"%s%s.dem\"", file_prefix, g_log_filename);
				g_log_warmod_dir = false;
			}
		}

		if (GetConVarBool(g_h_stats_enabled))
		{
			new String:filepath[128];
			if (DirExists(full_dir_path))
			{
				Format(filepath, sizeof(filepath), "%s/%s%s.log", save_dir, file_prefix, g_log_filename);
				g_log_file = OpenFile(filepath, "w");
				g_log_warmod_dir = true;
			}
			else if (DirExists("logs"))
			{
				Format(filepath, sizeof(filepath), "logs/%s%s.log", file_prefix, g_log_filename);
				g_log_file = OpenFile(filepath, "w");
				g_log_warmod_dir = false;
			}
		}

		LogPlayers();
	}

	if (!GetConVarBool(g_h_live_override))
	{
		ServerCommand("exec %s", live_config);
	}
	else
	{
		LiveOn3Override();
	}

	CreateTimer(5.5, Timer_ThirdRestartScoreInject, _, TIMER_FLAG_NO_MAPCHANGE);
	if (g_h_lo3_forward_timer != INVALID_HANDLE) KillTimer(g_h_lo3_forward_timer);
	g_h_lo3_forward_timer = CreateTimer(3.5, Timer_FireLO3Forward, _, TIMER_FLAG_NO_MAPCHANGE);
	if (g_h_restore_scores_timer != INVALID_HANDLE) KillTimer(g_h_restore_scores_timer);
	g_h_restore_scores_timer = CreateTimer(5.5, Timer_RestoreAllScores, _, TIMER_FLAG_NO_MAPCHANGE);

	g_match = true;
	g_live = false;

	SyncScoreboard();

	CreateTimer(10.0, AdvertGameTechSpecs);

	if (GetConVarBool(g_h_stats_enabled))
	{
		Log2Game("\"live_on_3\" (map \"%s\") (t \"%s\") (ct \"%s\") (status \"%d\") (version \"%s\")", g_map, g_t_name, g_ct_name, UpdateStatus(), WM_VERSION);
	}
}

stock LiveOn3Override()
{
	new Handle:kv = CreateKeyValues("live_override");
	new String:path[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, path, sizeof(path), "configs/warmod_live_override.txt");
	if (!FileToKeyValues(kv, path))
	{
		CloseHandle(kv);
		return false;
	}
	new String:text[128];

	if (KvJumpToKey(kv, "live_first_restart"))
	{
		KvGetString(kv, "text", text, sizeof(text));
		CreateTimer(0.5, RestartRound, 1);
		new Handle:datapack;
		CreateDataTimer(0.6, PrintToChatDelayed, datapack);
		WritePackString(datapack, text);
		KvGoBack(kv);
	}
	if (KvJumpToKey(kv, "live_second_restart"))
	{
		KvGetString(kv, "text", text, sizeof(text));
		CreateTimer(1.5, RestartRound, 1);
		new Handle:datapack;
		CreateDataTimer(1.6, PrintToChatDelayed, datapack);
		WritePackString(datapack, text);
		KvGoBack(kv);
	}
	if (KvJumpToKey(kv, "live_third_restart"))
	{
		KvGetString(kv, "text", text, sizeof(text));
		CreateTimer(2.5, RestartRound, 1);
		new Handle:datapack;
		CreateDataTimer(2.6, PrintToChatDelayed, datapack);
		WritePackString(datapack, text);
		KvGoBack(kv);


		CreateTimer(5.5, Timer_ThirdRestartScoreInject, _, TIMER_FLAG_NO_MAPCHANGE);
	}
	if (KvJumpToKey(kv, "live_finished"))
	{
		new String:key[8];
		for (new i = 1; i <= 5; i++)
		{
			IntToString(i, key, sizeof(key));
			Format(key, sizeof(key), "text%s", key);

			KvGetString(kv, key, text, sizeof(text));
			if (!StrEqual(text, ""))
			{
				new Handle:datapack;
				CreateDataTimer(3.5, PrintToChatDelayed, datapack);
				WritePackString(datapack, text);
			}
		}
	}
	CloseHandle(kv);
	return true;
}

/* AdvertGameTechSpecs */

public Action:AdvertGameTechSpecs(Handle:timer)
{
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i))
		{
			PrintToChat(i, "");
			PrintToChat(i, "");
		}
	}
}

/* KnifeOn3 */

public Action:KnifeOn3(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	g_t_knife = true;
	RemoveAllSpawnProtection();
	g_t_score = false;
	ReadyChangeAll(false);
	SetAllCancelled(false);
	ReadySystem(false);
	ToggleBombSites(false);

	if (GetConVarBool(g_h_stats_enabled))
	{
		Log2Game("\"knife_on_3\" (map \"%s\") (t \"%s\") (ct \"%s\")", g_map, g_t_name, g_ct_name);
	}

	new String:knife_config[64];
	GetConVarString(g_h_knife_config, knife_config, sizeof(knife_config));

	if (!GetConVarBool(g_h_live_override_knife))
	{
		ServerCommand("exec %s", knife_config);
	}
	else
	{
		KnifeOn3Override();
	}

	UpdateStatus();

	LogAction(client, -1, "\"knife_on_3\" (player \"%L\")", client);

	return Plugin_Handled;
}

stock KnifeOn3Override()
{
	new Handle:kv = CreateKeyValues("live_override");
	new String:path[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, path, sizeof(path), "configs/warmod_live_override_knife.txt");
	if (!FileToKeyValues(kv, path))
	{
		CloseHandle(kv);
		return false;
	}
	new String:text[128];

	if (KvJumpToKey(kv, "live_first_restart"))
	{
		KvGetString(kv, "text", text, sizeof(text));
		CreateTimer(0.5, RestartRound, 1);
		new Handle:datapack;
		CreateDataTimer(0.6, PrintToChatDelayed, datapack);
		WritePackString(datapack, text);
		KvGoBack(kv);
	}
	if (KvJumpToKey(kv, "live_second_restart"))
	{
		KvGetString(kv, "text", text, sizeof(text));
		CreateTimer(1.5, RestartRound, 1);
		new Handle:datapack;
		CreateDataTimer(1.6, PrintToChatDelayed, datapack);
		WritePackString(datapack, text);
		KvGoBack(kv);
	}
	if (KvJumpToKey(kv, "live_third_restart"))
	{
		KvGetString(kv, "text", text, sizeof(text));
		CreateTimer(2.5, RestartRound, 1);
		new Handle:datapack;
		CreateDataTimer(2.6, PrintToChatDelayed, datapack);
		WritePackString(datapack, text);
		KvGoBack(kv);
	}
	if (KvJumpToKey(kv, "live_finished"))
	{
		new String:key[8];
		for (new i = 1; i <= 5; i++)
		{
			IntToString(i, key, sizeof(key));
			Format(key, sizeof(key), "text%s", key);

			KvGetString(kv, key, text, sizeof(text));
			if (!StrEqual(text, ""))
			{
				new Handle:datapack;
				CreateDataTimer(5.6, PrintToChatDelayed, datapack);
				WritePackString(datapack, text);
			}
		}
	}
	CloseHandle(kv);
	return true;
}

/* ChooseTeam */

public Action:ChooseTeam(client, args)
{
	if (!IsActive(client, true))
	{
		return Plugin_Continue;
	}

	if (client == 0)
	{
		return Plugin_Continue;
	}

	new max_players = GetConVarInt(g_h_max_players);
	if (g_match && max_players != 0 && GetClientTeam(client) <= 1 && CS_GetPlayingCount() >= max_players)
	{
		WM_CPrintToChat(client, "%t", "Maximum Players");
		ChangeClientTeam(client, SPECTATOR_TEAM);
		return Plugin_Stop;
	}

	return Plugin_Continue;
}

/* RestrictBuy */

public Action:RestrictBuy(client, args)
{
	if (!IsActive(client, true))
	{
		return Plugin_Continue;
	}

	if (client == 0)
	{
		return Plugin_Continue;
	}

	new String:arg[128];
	GetCmdArgString(arg, 128);

	if (StrEqual(arg, "nvgs", false) && GetConVarBool(g_h_night_vision))
	{
		WM_CPrintToChat(client, "%t", "Nightvision Blocked");
		return Plugin_Handled;
	}

	new String:the_weapon[32];
	Format(the_weapon, sizeof(the_weapon), "%s", arg);
	ReplaceString(the_weapon, sizeof(the_weapon), "\"", "");
	ReplaceString(the_weapon, sizeof(the_weapon), "weapon_", "");
	ReplaceString(the_weapon, sizeof(the_weapon), "item_", "");

	if (g_t_knife || (!g_live && !g_match))
	{
		if (StrContains(the_weapon, "hegren", false) != -1 || 
			/* StrContains */
			StrContains(the_weapon, "flash", false) != -1 || 
			/* StrContains */
			StrContains(the_weapon, "smokegrenade", false) != -1)
		{
			WM_CPrintToChat(client, "%t", "Warmup Buy Blocked");
			return Plugin_Handled;
		}
	}

	return Plugin_Continue;
}

/* ReadyList */

public Action:ReadyList(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	new String:player_name[32];
	new player_count;

	WM_CReplyToCommand(client, "%T:", "Ready System", LANG_SERVER);
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			GetClientName(i, player_name, sizeof(player_name));
			if (g_player_list[i] == PLAYER_UNREADY)	{
				ReplyToCommand(client, "unready > %s", player_name);
				player_count++;
			}
		}
	}
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			GetClientName(i, player_name, sizeof(player_name));
			if (g_player_list[i] == PLAYER_READY)
			{
				ReplyToCommand(client, "ready > %s", player_name);
				player_count++;
			}
		}
	}
	if (player_count == 0)
	{
		ReplyToCommand(client, "%T", "No Players Found", LANG_SERVER);
	}

	return Plugin_Handled;
}

/* NotLive */

public Action:NotLive(client, args)
{ 
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	ResetHalf(false);

	if (client == 0)
	{
		WM_PrintToServer("%T", "Half Reset", LANG_SERVER);
	}

	LogAction(client, -1, "\"half_reset\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* CancelMatch */

public Action:CancelMatch(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	ReadyChangeAll(false);
	SetAllCancelled(false);
	ReadySystem(false);
	KillMatchStartTimers();
	CallForwardSafe(g_f_on_match_cancelled);   
	ResetMatch(false);

	if (client == 0)
	{
		WM_PrintToServer("%T", "Match Reset", LANG_SERVER);
	}

	LogAction(client, -1, "\"match_reset\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* CancelKnife */

public Action:CancelKnife(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	if (g_t_knife)
	{
		if (GetConVarBool(g_h_stats_enabled))
		{
			Log2Game("\"knife_reset\"");
		}

		g_t_knife = false;
		g_t_had_knife = false;
		ToggleBombSites(false);
		ServerCommand("mp_restartgame 1");
		for (new x = 1; x <= 3; x++)
		{
			WM_CPrintToChatAll("%t", "Knife Round Cancelled");
		}
		if (client == 0)
		{
			WM_PrintToServer("%T", "Knife Round Cancelled", LANG_SERVER);
		}
	}
	else
	{
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Knife Round Inactive");
		}
		else
		{
			WM_PrintToServer("%T", "Knife Round Inactive", LANG_SERVER);
		}
	}

	UpdateStatus();

	LogAction(client, -1, "\"knife_reset\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* ReadySystem */

ReadySystem(bool:enable)
{
	if (enable)
	{
		if (GetConVarBool(g_h_stats_enabled))
		{
			Log2Game("\"ready_system\" \"enable\"");
		}
		g_ready_enabled = true;
	}
	else
	{
		if (GetConVarBool(g_h_stats_enabled))
		{
			Log2Game("\"ready_system\" \"disable\"");
		}
		g_ready_enabled = false;
	}
}

/* ShowInfo */

ShowInfo(client, bool:enable, bool:priv, time)
{
	if (!IsActive(client, true))
	{
		return;
	}

	if (priv && g_cancel_list[client])
	{
		return;
	}

	if (!GetConVarBool(g_h_show_info))
	{
		return;
	}

	if (!enable)
	{
		g_m_ready_up = CreatePanel();
		new String:panel_title[128];

		Format(panel_title, sizeof(panel_title), "%t", "Panel Ready Title Disabled");
		SetPanelTitle(g_m_ready_up, panel_title);

		for (new i = 1; i <= MaxClients; i++)
		{
			if (IsClientInGame(i) && !IsFakeClient(i))
			{
				SendPanelToClient(g_m_ready_up, i, Handler_DoNothing, time);
			}
		}

		CloseHandle(g_m_ready_up);

		UpdateStatus();

		return;
	}

	new String:players_unready[192];
	new String:player_name[32];
	new String:player_temp[192];

	for (new i = 1; i <= MaxClients; i++)
	{
		if (g_player_list[i] == PLAYER_UNREADY && IsClientInGame(i) && !IsFakeClient(i))
		{
			GetClientName(i, player_name, sizeof(player_name));
			Format(player_temp, sizeof(player_temp), "  %s\n", player_name);
			StrCat(players_unready, sizeof(players_unready), player_temp);
		}
	}

	if (priv)
	{
		DispInfo(client, players_unready, time);
	}
	else
	{
		for (new i = 1; i <= MaxClients; i++)
		{
			if (IsClientInGame(i) && !IsFakeClient(i) && !g_cancel_list[i])
			{
				DispInfo(i, players_unready, time);
			}
		}
	}
	UpdateStatus();
}

/* DispInfo */

DispInfo(client, String:players_unready[], time)
{
	new String:Temp[128];
	SetGlobalTransTarget(client);

	g_m_ready_up = CreatePanel();
	Format(Temp, sizeof(Temp), "%t", "Panel Ready Title");
	SetPanelTitle(g_m_ready_up, Temp);
	DrawPanelText(g_m_ready_up, "\n \n");
	Format(Temp, sizeof(Temp), "%t", "Match Begin Msg", GetConVarInt(g_h_min_ready));
	DrawPanelItem(g_m_ready_up, Temp);
	DrawPanelText(g_m_ready_up, "\n \n");	
	Format(Temp, sizeof(Temp), "%t", "Info Not Ready");
	DrawPanelItem(g_m_ready_up, Temp);
	DrawPanelText(g_m_ready_up, players_unready);
	DrawPanelText(g_m_ready_up, " \n");
	Format(Temp, sizeof(Temp), "%t", "Info Exit");
	DrawPanelItem(g_m_ready_up, Temp);
	SendPanelToClient(g_m_ready_up, client, Handler_ReadySystem, time);
	CloseHandle(g_m_ready_up);
}

/* RefreshAllInfoPanels */

stock RefreshAllInfoPanels()
{
	if (g_live || !g_ready_enabled || !GetConVarBool(g_h_show_info))
	{
		return;
	}

	new String:players_unready[512];
	new String:player_name[32];
	new String:player_temp[64];

	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			if (g_player_list[i] == PLAYER_UNREADY)
			{
				GetClientName(i, player_name, sizeof(player_name));
				Format(player_temp, sizeof(player_temp), "  %s\n", player_name);
				StrCat(players_unready, sizeof(players_unready), player_temp);
			}
		}
	}

	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && g_bInfoPanelOpen[i] && !g_cancel_list[i])
		{
			DispInfo(i, players_unready, 2);
		}
	}
}

/* Timer_AutoRefreshInfo */

public Action:Timer_AutoRefreshInfo(Handle:timer)
{
	if (g_live || !g_ready_enabled)
	{
		return Plugin_Continue;
	}

	new bool:hasOpenPanels = false;
	for (new i = 1; i <= MaxClients; i++)
	{
		if (g_bInfoPanelOpen[i] && IsClientInGame(i) && !IsFakeClient(i))
		{
			hasOpenPanels = true;
			break;
		}
	}

	if (hasOpenPanels)
	{
		RefreshAllInfoPanels();
	}

	return Plugin_Continue;
}

/* ReadyChangeAll */

ReadyChangeAll(bool:up)
{
	if (up)
	{
		if (GetConVarBool(g_h_stats_enabled))
		{
			Log2Game("\"ready_all\"");
		}
		for (new i = 1; i <= MaxClients; i++)
		{
			if (IsClientInGame(i) && !IsFakeClient(i) &&   GetClientTeam(i) > 1)
			{
				g_player_list[i] = PLAYER_READY;
			}
		}
	}
	else
	{
		if (GetConVarBool(g_h_stats_enabled))
		{
			Log2Game("\"unready_all\"");
		}
		for (new i = 1; i <= MaxClients; i++)
		{
			if (IsClientInGame(i) && !IsFakeClient(i) &&   GetClientTeam(i) > 1)
			{
				g_player_list[i] = PLAYER_UNREADY;
			}
		}
	}
}

/* IsReadyEnabled */

IsReadyEnabled(client, bool:silent)
{
	#pragma unused client, silent
	return g_ready_enabled;
}

/* ReadyModeHalftimeWaits */

ReadyModeHalftimeWaits()
{
	new mode = GetConVarInt(g_h_ready_system);
	return (mode == 2);
}

/* ReadyWarmupShouldAutoEnable */

ReadyWarmupShouldAutoEnable()
{
	new mode = GetConVarInt(g_h_ready_system);
	return (mode > 0);
}

/* IsLive */

IsLive(client, bool:silent)
{
	if (!g_live)
	{
		return false;
	}
	else
	{
		if (!silent)
		{
			if (client != 0)
			{
				WM_CPrintToChat(client, "%t", "Match Is Live");
			}
			else
			{
				WM_PrintToServer("%T", "Match Is Live", LANG_SERVER);
			}
		}
	}
	return true;
}

/* IsActive */

IsActive(client, bool:silent)
{
	if (g_active)
	{
		return true;
	}
	else
	{
		if (!silent)
		{
			if (client != 0)
			{
				WM_CPrintToChat(client, "%t", "WarMod Inactive");
			}
			else
			{
				WM_PrintToServer("%T", "WarMod Inactive", LANG_SERVER);
			}
		}
	}
	return false;
}

/* IsAdminCmd */

IsAdminCmd(client, bool:silent)
{
	if (client == 0 || !GetConVarBool(g_h_rcon_only))
	{
		return true;
	}
	else
	{
		if (!silent)
		{
			WM_CPrintToChat(client, "%t", "WarMod Rcon Only");
		}
	}
	return false;
}

/* OnActiveChange */

public OnActiveChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (StringToInt(newVal) != 0)
	{
		g_active = true;
	}
	else
	{
		g_active = false;
	}
}
/* OnReqNameChange */

public OnReqNameChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	CheckReady();
}

/* OnMinReadyChange */

public OnMinReadyChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (StrEqual(oldVal, newVal, false))
	{
		return;
	}

	if (!g_match && g_ready_enabled)
	{
		CheckReady();
	}
}

/* OnStatsTraceChange */

public OnStatsTraceChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (g_stats_trace_timer != INVALID_HANDLE)
	{
		KillTimer(g_stats_trace_timer);
		g_stats_trace_timer = INVALID_HANDLE;
	}
	if (!StrEqual(newVal, "0", false))
	{
		g_stats_trace_timer = CreateTimer(GetConVarFloat(g_h_stats_trace_delay), Stats_Trace, _, TIMER_REPEAT|TIMER_FLAG_NO_MAPCHANGE);
	}
}

/* OnStatsTraceDelayChange */

public OnStatsTraceDelayChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (g_stats_trace_timer != INVALID_HANDLE)
	{
		KillTimer(g_stats_trace_timer);
		g_stats_trace_timer = INVALID_HANDLE;
	}
	if (GetConVarBool(g_h_stats_trace_enabled))
	{
		g_stats_trace_timer = CreateTimer(GetConVarFloat(g_h_stats_trace_delay), Stats_Trace, _, TIMER_REPEAT|TIMER_FLAG_NO_MAPCHANGE);
	}
}

/* OnReadySystemChange */

public OnReadySystemChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (!IsActive(0, true))
	{
		return;
	}

	new mode = StringToInt(newVal);
	if (!g_match && !g_ready_enabled && ReadyWarmupShouldAutoEnable())
	{
		ReadySystem(true);
		ReadyChangeAll(false);
		SetAllCancelled(false);
	}
	else if (mode == 0 && g_ready_enabled)
	{
		ReadySystem(false);
	}
}

/* OnTChange */

public OnTChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (!StrEqual(newVal, ""))
	{
		Format(g_t_name, sizeof(g_t_name), "%s", newVal);
	}
	else
	{
		Format(g_t_name, sizeof(g_t_name), "%s", DEFAULT_T_NAME);
		SetConVarStringHidden(g_h_t, DEFAULT_T_NAME);
	}

	SyncScoreboardTeamNames();
	CheckReady();
}

/* OnCTChange */

public OnCTChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (!StrEqual(newVal, ""))
	{
		Format(g_ct_name, sizeof(g_ct_name), "%s", newVal);
	}
	else
	{
		Format(g_ct_name, sizeof(g_ct_name), "%s", DEFAULT_CT_NAME);
		SetConVarStringHidden(g_h_ct, DEFAULT_CT_NAME);
	}

	SyncScoreboardTeamNames();
	CheckReady();
}

/* Handler_ReadySystem */

public Handler_ReadySystem(Handle:menu, MenuAction:action, param1, param2)
{
	if (action == MenuAction_Select)
	{
		if (param2 == 3)
		{
			g_bInfoPanelOpen[param1] = false;
			g_cancel_list[param1] = true;
		}
	}
	else if (action == MenuAction_Cancel)
	{
		if (param2 == MenuCancel_Exit || param2 == MenuCancel_ExitBack)
		{
			g_bInfoPanelOpen[param1] = false;
			g_cancel_list[param1] = true;
		}
	}
}

/* Handler_DoNothing */

public Handler_DoNothing(Handle:menu, MenuAction:action, param1, param2)
{
}

/* SetAllCancelled */

public SetAllCancelled(bool:cancelled)
{
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) > 1)
		{
			g_cancel_list[i] = cancelled;
		}
	}
}

/* ChangeT */

public Action:ChangeT(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	new String:name[32];

	if (GetCmdArgs() > 0)
	{
		GetCmdArgString(name, sizeof(name));
		StripQuotes(name);
		Format(g_t_name, sizeof(g_t_name), "%s", name);
		SetConVarStringHidden(g_h_t, name);
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Change T Name", name);
		}
		else
		{
			WM_PrintToServer("%T", "Change T Name", LANG_SERVER, name);
		}
		CheckReady();
		LogAction(client, -1, "\"set_t_name\" (player \"%L\") (name \"%s\")", client, name);
	}
	else
	{
		GetConVarString(g_h_t, name, sizeof(name));
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "T Name Query", name);
		}
		else
		{
			WM_PrintToServer("%T", "T Name Query", LANG_SERVER, name);
		}
	}

	return Plugin_Handled;
}

/* ChangeCT */

public Action:ChangeCT(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	new String:name[32];

	if (GetCmdArgs() > 0)
	{
		GetCmdArgString(name, sizeof(name));
		StripQuotes(name);
		Format(g_ct_name, sizeof(g_ct_name), "%s", name);
		SetConVarStringHidden(g_h_ct, name);
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "Change CT Name", name);
		}
		else
		{
			WM_PrintToServer("%T", "Change CT Name", LANG_SERVER, name);
		}
		CheckReady();
		LogAction(client, -1, "\"set_ct_name\" (player \"%L\") (name \"%s\")", client, name);
	}
	else
	{
		GetConVarString(g_h_ct, name, sizeof(name));
		if (client != 0)
		{
			WM_CPrintToChat(client, "%t", "CT Name Query", name);
		}
		else
		{
			WM_PrintToServer("%T", "CT Name Query", LANG_SERVER, name);
		}
	}

	return Plugin_Handled;
}

/* SayChat */

public Action:SayChat(client, args)
{
	if (!IsActive(0, true))
	{
		return Plugin_Continue;
	}

	if (client == 0 && args != 0)
	{
		if (GetConVarBool(g_h_modifiers))
		{
			new String:text[192];
			GetCmdArgString(text, sizeof(text));		
			WM_CPrintToChatAll("%s", text);
			LogToGame("\"%L\" say \"%s\"", client, text);
			return Plugin_Handled;
		}
		else
		{
			return Plugin_Continue;
		}
	}
	else
	{
		new String:text[192];
		new start_index;
		GetCmdArgString(text, sizeof(text));

		new text_len = strlen(text);
		if (text_len > 0 && text[text_len-1] == '"')
		{
			text[text_len-1] = '\0';
			start_index = 1;
		}

		if (text[start_index] == '@' && GetConVarBool(g_h_global_chat))
		{
			if (CheckAdminForChat(client))
			{
				new String:message[192];
				strcopy(message, 192, text[start_index + 1]);

				for (new i = 1; i <= MaxClients; i++)
				{
					if (IsClientInGame(i) && !IsFakeClient(i))
					{
						WM_CPrintToChat(i, "%s", message);
					}
				}

				LogToGame("\"%L\" say \"%s\"", 0, message);
			}
			else
			{
				WM_CPrintToChat(client, "%t", "No Permission");
			}
			return Plugin_Handled;
		}

		new msg_start;

		if (text[start_index] == '!' || text[start_index] == '.' || text[start_index] == '/')
		{
			msg_start = 1;
		}

		new String:message[192];
		strcopy(message, 192, text[start_index + msg_start]);

		new String:name[64];
		GetClientName(client, name, sizeof(name));

		if (msg_start == 0)
		{
			return Plugin_Continue;
		}

		new String:command[192];
		new String:split_str[8][32];
		ExplodeString(text[start_index + msg_start], " ", split_str, 8, 32);
		strcopy(command, 192, split_str[0]);

		if (StrEqual(command, "ready", false) || StrEqual(command, "rdy", false) || StrEqual(command, "r", false))
		{
			ReadyUp(client);
		}
		else if (StrEqual(command, "unready", false) || StrEqual(command, "notready", false) || StrEqual(command, "unrdy", false) || StrEqual(command, "notrdy", false) || StrEqual(command, "ur", false) || StrEqual(command, "nr", false))
		{
			ReadyDown(client);
		}
		else if (StrEqual(command, "scores", false) || StrEqual(command, "score", false) || StrEqual(command, "s", false))
		{
			ShowScore(client);
		}
		else if (StrEqual(command, "info", false) || StrEqual(command, "i", false))
		{
			if (GetConVarBool(g_h_show_info))
			{
				ReadyInfoPriv(client);
			}
			else
			{
				WM_CPrintToChat(client, "%t", "ShowInfo Disabled");
			}
			return Plugin_Continue;
		}
		else
		{
			return Plugin_Continue;
		}

		new String:LogString[192];
		CS_GetLogString(client, LogString, sizeof(LogString));
		LogToGame("\"%s\" say \"%s\"", LogString, text[start_index]);

		return Plugin_Handled;
	}
}

/* SayTeamChat */

public Action:SayTeamChat(client, args)
{
	if (!IsActive(0, true))
	{
		return Plugin_Continue;
	}

	if (client != 0 && args != 0)
	{
		new String:text[192];
		GetCmdArgString(text, sizeof(text));

		new start_index;
		new text_len = strlen(text);
		if (text_len > 0 && text[text_len-1] == '"')
		{
			text[text_len-1] = '\0';
			start_index = 1;
		}

		new String:LogString[192];
		CS_GetLogString(client, LogString, sizeof(LogString));

		LogToGame("\"%s\" say_team \"%s\"", LogString, text[start_index]);

		new msg_start = 0;

		if (text[start_index] == '!' || text[start_index] == '.' || text[start_index] == '/')
		{
			msg_start = 1;
		}

		if (msg_start == 1)
		{
			new String:command[192];
			new String:split_str[8][32];
			ExplodeString(text[start_index + msg_start], " ", split_str, 8, 32);
			strcopy(command, 192, split_str[0]);

			if (StrEqual(command, "ready", false) || StrEqual(command, "rdy", false) || StrEqual(command, "r", false))
			{
				ReadyUp(client);
				return Plugin_Handled;
			}
			else if (StrEqual(command, "unready", false) || StrEqual(command, "notready", false) || StrEqual(command, "unrdy", false) || StrEqual(command, "notrdy", false) || StrEqual(command, "ur", false) || StrEqual(command, "nr", false))
			{
				ReadyDown(client);
				return Plugin_Handled;
			}
			else if (StrEqual(command, "scores", false) || StrEqual(command, "score", false) || StrEqual(command, "s", false))
			{
				ShowScore(client);
				return Plugin_Handled;
			}
			else if (StrEqual(command, "info", false) || StrEqual(command, "i", false))
			{
				if (GetConVarBool(g_h_show_info))
				{
					ReadyInfoPriv(client);
				}
				else
				{
					WM_CPrintToChat(client, "%t", "ShowInfo Disabled");
				}
				return Plugin_Continue;
			}
		}

		return Plugin_Continue;
	}

	return Plugin_Continue;
}

/* SwitchScores */

SwitchScores()
{
	new temp;

	temp = g_scores[SCORE_T][SCORE_FIRST_HALF];
	g_scores[SCORE_T][SCORE_FIRST_HALF] = g_scores[SCORE_CT][SCORE_FIRST_HALF];
	g_scores[SCORE_CT][SCORE_FIRST_HALF] = temp;

	temp = g_scores[SCORE_T][SCORE_SECOND_HALF];
	g_scores[SCORE_T][SCORE_SECOND_HALF] = g_scores[SCORE_CT][SCORE_SECOND_HALF];
	g_scores[SCORE_CT][SCORE_SECOND_HALF] = temp;

	for (new i = 0; i <= g_overtime_count; i++)
	{
		temp = g_scores_overtime[SCORE_T][i][SCORE_FIRST_HALF];
		g_scores_overtime[SCORE_T][i][SCORE_FIRST_HALF] = g_scores_overtime[SCORE_CT][i][SCORE_FIRST_HALF];
		g_scores_overtime[SCORE_CT][i][SCORE_FIRST_HALF] = temp;

		temp = g_scores_overtime[SCORE_T][i][SCORE_SECOND_HALF];
		g_scores_overtime[SCORE_T][i][SCORE_SECOND_HALF] = g_scores_overtime[SCORE_CT][i][SCORE_SECOND_HALF];
		g_scores_overtime[SCORE_CT][i][SCORE_SECOND_HALF] = temp;
	}

	SyncScoreboard();
}

/* SwitchTeamNames */

SwitchTeamNames()
{
	new bool:t_custom  = !StrEqual(g_t_name,  DEFAULT_T_NAME,  false);
	new bool:ct_custom = !StrEqual(g_ct_name, DEFAULT_CT_NAME, false);

	if (!t_custom && !ct_custom)
	{
		return;
	}

	new String:temp[64];

	if (t_custom && ct_custom)
	{
		temp = g_t_name;
		g_t_name = g_ct_name;
		SetConVarStringHidden(g_h_t, g_ct_name);
		g_ct_name = temp;
		SetConVarStringHidden(g_h_ct, temp);
	}
	else if (t_custom)
	{
		g_ct_name = g_t_name;
		SetConVarStringHidden(g_h_ct, g_ct_name);
		Format(g_t_name, sizeof(g_t_name), "%s", DEFAULT_T_NAME);
		SetConVarStringHidden(g_h_t, DEFAULT_T_NAME);
	}
	else
	{
		g_t_name = g_ct_name;
		SetConVarStringHidden(g_h_t, g_t_name);
		Format(g_ct_name, sizeof(g_ct_name), "%s", DEFAULT_CT_NAME);
		SetConVarStringHidden(g_h_ct, DEFAULT_CT_NAME);
	}
}

/* SwapAll */

public Action:SwapAll(client, args)
{
	if (!IsActive(client, false))
	{
		return Plugin_Handled;
	}

	if (!IsAdminCmd(client, false))
	{
		return Plugin_Handled;
	}

	SavePlayerScores();
	CS_SwapTeams();
	SwitchScores();

	SwitchTeamNames();

	CreateTimer(1.0, Timer_SyncScoreboard, _, TIMER_FLAG_NO_MAPCHANGE);
	LogAction(client, -1, "\"team_swap\" (player \"%L\")", client);

	return Plugin_Handled;
}

/* Command_AutoHalfLive */

public Action:Command_AutoHalfLive(client, args)
{
	if (!IsActive(0, true))
	{
		return Plugin_Handled;
	}

	if (ReadyModeHalftimeWaits())
	{
		if (client != 0)
		{
			ReplyToCommand(client, "[WM] wm_ready_system is 2 - halftime waits for .ready, auto half live is not used.");
		}
		return Plugin_Handled;
	}

	if (g_live || g_t_knife)
	{
		if (client != 0)
		{
			ReplyToCommand(client, "[WM] Can only be used during a halftime or overtime break.");
		}
		return Plugin_Handled;
	}

	if (g_h_half_wait_timer != INVALID_HANDLE)
	{
		KillTimer(g_h_half_wait_timer);
	}

	g_half_wait_ticks = 0;

	if (args >= 1)
	{
		new String:arg1[16];
		GetCmdArg(1, arg1, sizeof(arg1));
		if (StrEqual(arg1, "now", false) || StrEqual(arg1, "1", false))
		{
			g_half_wait_ticks = 10;
		}
	}

	g_h_half_wait_timer = CreateTimer(1.0, Timer_HalfWaitChosen, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);

	if (client != 0)
	{
		ReplyToCommand(client, "[WM] Halftime auto Live on 3 armed - goes live once %d player(s) have respawned.", GetConVarInt(g_h_min_ready));
	}
	return Plugin_Handled;
}

/* Swap */

public Action:Swap(Handle:timer)
{
	if (!IsActive(0, true))
	{
		return Plugin_Stop;
	}

	ResetSwitchCameraTimers();

	if (!g_live)
	{
		RemoveAllSpawnProtection();
		CallForwardSafe(g_f_on_half_swap_starting);
		CS_SwapTeamsChoice();

		CallForwardSafe(g_f_on_half_swap);


		CreateTimer(2.0, Timer_FireHalfTimeForward, _, TIMER_FLAG_NO_MAPCHANGE);

		CreateTimer(1.0, Timer_SyncScoreboard, _, TIMER_FLAG_NO_MAPCHANGE);

		CreateTimer(0.5, Timer_SwapScoreRestore, _, TIMER_FLAG_NO_MAPCHANGE);

		if (!ReadyModeHalftimeWaits() && GetConVarBool(g_h_half_auto_live))
		{
			if (g_h_half_wait_timer != INVALID_HANDLE)
			{
				KillTimer(g_h_half_wait_timer);
			}
			g_half_wait_ticks = 0;
			g_h_half_wait_timer = CreateTimer(1.0, Timer_HalfWaitChosen, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
		}
	}
	return Plugin_Stop;
}


/* Timer_FireHalfTimeForward */

public Action:Timer_FireHalfTimeForward(Handle:timer)
{
	if (g_match && !g_live)
	{
		CallForwardSafe(g_f_on_half_time);
	}
	return Plugin_Stop;
}

/* StopRecord */

public Action:StopRecord(Handle:timer)
{
	if (!g_match)
	{
		ServerCommand("tv_stoprecord");
	}
}

/* ShowDamage */

public Action:ShowDamage(Handle:timer, any:dead_only)
{
	for (new i = 1; i <= MaxClients; i++)
	{
		if (user_damage[i][0] != '\0' && IsClientInGame(i) && !IsFakeClient(i) && (!dead_only || (dead_only && !IsPlayerAlive(i))))
		{
			PrintToConsole(i, user_damage[i]);
			user_damage[i][0] = '\0';
		}
	}
}

/* SpecNextFake */

public Action:SpecNextFake(Handle:timer, any:client)
{
	if (!g_live)
	{
		ResetSwitchCameraTimer(client, false);
		return Plugin_Stop;
	}
	ResetSwitchCameraTimer(client, false);
	if (IsClientInGame(client) && GetClientTeam(client) > 0 && !IsPlayerAlive(client))
	{
		SpecNext(client, 0.4);
	}
	return Plugin_Stop;
}

/* SetSpecTimer */

public Action:SetSpecTimer(Handle:timer, any:client)
{
	if (!g_live)
	{
		return Plugin_Stop;
	}
	if (IsClientInGame(client) && GetClientTeam(client) > 0 && !IsPlayerAlive(client))
	{
		FakeClientCommandEx(client, "spec_next");
		FakeClientCommandEx(client, "spec_mode 1");
		if (g_h_fade_to_black == INVALID_HANDLE)
		{
			g_h_fade_to_black = FindConVar("mp_fadetoblack");
		}
		if (g_h_fade_to_black != INVALID_HANDLE && GetConVarInt(g_h_fade_to_black) == 2)
		{
			new targets[2];
			targets[0] = client;
			new Handle:message = StartMessage("Fade", targets, 1, 1);
			BfWriteShort(message, 1536);
			BfWriteShort(message, 1536);
			BfWriteShort(message, (0x0001 | 0x0010));
			BfWriteByte(message, 0);
			BfWriteByte(message, 0);
			BfWriteByte(message, 0);
			BfWriteByte(message, 0);
			EndMessage();
		}
	}
	return Plugin_Stop;
}

/* RemoveRagdoll */

public Action:RemoveRagdoll(Handle:timer, any:victim)
{
	if (!IsActive(0, true))
	{
		return;
	}

	if (IsValidEntity(victim) && !IsPlayerAlive(victim))
	{
		new player_ragdoll = GetEntDataEnt2(victim, g_i_ragdolls);
		if (player_ragdoll != -1)
		{
			RemoveEdict(player_ragdoll);
		}
		if (HasEntProp(victim, Prop_Send, "m_hRagdoll"))
		{
			SetEntPropEnt(victim, Prop_Send, "m_hRagdoll", -1);
		}
	}
}

/* Log2Game */

Log2Game(const String:Format[], any:...)
{
	decl String:buffer[1024];
	VFormat(buffer, sizeof(buffer), Format, 2);
	new stats_method = GetConVarInt(g_h_stats_method);
	if (stats_method == 0 || stats_method == 2)
	{
		LogToGame("WarMod triggered %s", buffer);
	}
	if ((stats_method == 1 || stats_method == 2) && g_log_file != INVALID_HANDLE)
	{
		LogToOpenFileEx(g_log_file, buffer);
	}
}

/* LogPlayers */

LogPlayers()
{
	new String:player_name[32];
	new String:authid[32];
	new String:team[32];
	new String:authip[32];
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && GetClientTeam(i) > 1 && !IsFakeClient(i))
		{
			GetClientName(i, player_name, sizeof(player_name));
			GetClientAuthId(i, AuthId_Engine, authid, sizeof(authid));
			GetClientIP(i, authip, sizeof(authip));

			if (GetClientTeam(i) == TERRORIST_TEAM)
			{
				team = "TERRORIST";
			}
			else if (GetClientTeam(i) == COUNTER_TERRORIST_TEAM)
			{
				team = "CT";
			}
			else if (GetClientTeam(i) == SPECTATOR_TEAM)
			{
				team = "Spectator";
			}

			Log2Game("\"player_status\" \"%s<%s><%s><%s>\"", player_name, authid, authip, team);
		}
	}
}

/* Stats_Trace */

public Action:Stats_Trace(Handle:timer)
{
	if (GetConVarBool(g_h_stats_enabled))
	{
		new String:log_string[256];
		for (new i = 1; i <= MaxClients; i++)
		{
			if (IsClientInGame(i) && GetClientTeam(i) > 1 && !IsFakeClient(i) && IsPlayerAlive(i))
			{
				CS_GetAdvLogString(i, log_string, sizeof(log_string));
				Log2Game("\"player_trace\" (player \"%s\")", log_string);
			}
		}
	}
	return Plugin_Continue;
}

/* RenameLogs */

RenameLogs()
{
	new String:save_dir[128];
	GetConVarString(g_h_save_file_dir, save_dir, sizeof(save_dir));
	if (g_log_file != INVALID_HANDLE)
	{
		CloseHandle(g_log_file);
		g_log_file = INVALID_HANDLE;
		new String:old_log_filename[128];
		new String:new_log_filename[128];
		if (g_log_warmod_dir)
		{
			Format(old_log_filename, sizeof(old_log_filename), "%s/_%s.log", save_dir, g_log_filename);
			Format(new_log_filename, sizeof(new_log_filename), "%s/%s.log", save_dir, g_log_filename);
		}
		else
		{
			Format(old_log_filename, sizeof(old_log_filename), "logs/_%s.log", g_log_filename);
			Format(new_log_filename, sizeof(new_log_filename), "logs/%s.log", g_log_filename);
		}
		RenameFile(new_log_filename, old_log_filename);
	}
	CreateTimer(15.0, RenameDemos);
}

/* RenameDemos */

public Action:RenameDemos(Handle:timer)
{
	new String:save_dir[128];
	GetConVarString(g_h_save_file_dir, save_dir, sizeof(save_dir));
	new String:old_demo_filename[128];
	new String:new_demo_filename[128];
	if (g_log_warmod_dir)
	{
		Format(old_demo_filename, sizeof(old_demo_filename), "%s/_%s.dem", save_dir, g_log_filename);
		Format(new_demo_filename, sizeof(new_demo_filename), "%s/%s.dem", save_dir, g_log_filename);
	}
	else
	{
		Format(old_demo_filename, sizeof(old_demo_filename), "_%s.dem", g_log_filename);
		Format(new_demo_filename, sizeof(new_demo_filename), "%s.dem", g_log_filename);	
	}
	RenameFile(new_demo_filename, old_demo_filename);
}

/* ResetPlayerStats */

ResetPlayerStats(client)
{
	for (new i = 0; i < NUM_WEAPONS; i++)
	{
		for (new x = 0; x < LOG_HIT_NUM; x++)
		{
			weapon_stats[client][i][x] = 0;
		}
	}
}

/* ResetClutchStats */

ResetClutchStats()
{
	for (new i = 1; i <= MaxClients; i++)
	{
		clutch_stats[i][CLUTCH_LAST] = 0;
		clutch_stats[i][CLUTCH_VERSUS] = 0;
		clutch_stats[i][CLUTCH_FRAGS] = 0;
		clutch_stats[i][CLUTCH_WON] = 0;
	}
}

/* LogPlayerStats */

LogPlayerStats(client)
{
	if (IsClientInGame(client) && GetClientTeam(client) > 1)
	{
		new String:log_string[256];
		CS_GetLogString(client, log_string, sizeof(log_string));
		for (new i = 0; i < NUM_WEAPONS; i++)
		{
			if (weapon_stats[client][i][LOG_HIT_SHOTS] > 0 || weapon_stats[client][i][LOG_HIT_DEATHS] > 0)
			{
				Log2Game("\"weapon_stats\" (player \"%s\") (weapon \"%s\") (shots \"%d\") (hits \"%d\") (kills \"%d\") (headshots \"%d\") (tks \"%d\") (damage \"%d\") (deaths \"%d\") (head \"%d\") (chest \"%d\") (stomach \"%d\") (leftarm \"%d\") (rightarm \"%d\") (leftleg \"%d\") (rightleg \"%d\") (generic \"%d\")", log_string, weapon_list[i], weapon_stats[client][i][LOG_HIT_SHOTS], weapon_stats[client][i][LOG_HIT_HITS], weapon_stats[client][i][LOG_HIT_KILLS], weapon_stats[client][i][LOG_HIT_HEADSHOTS], weapon_stats[client][i][LOG_HIT_TEAMKILLS], weapon_stats[client][i][LOG_HIT_DAMAGE], weapon_stats[client][i][LOG_HIT_DEATHS], weapon_stats[client][i][LOG_HIT_HEAD], weapon_stats[client][i][LOG_HIT_CHEST], weapon_stats[client][i][LOG_HIT_STOMACH], weapon_stats[client][i][LOG_HIT_LEFTARM], weapon_stats[client][i][LOG_HIT_RIGHTARM], weapon_stats[client][i][LOG_HIT_LEFTLEG], weapon_stats[client][i][LOG_HIT_RIGHTLEG], weapon_stats[client][i][LOG_HIT_GENERIC]);
			}
		}
		new round_stats[LOG_HIT_NUM];
		for (new i = 0; i < NUM_WEAPONS; i++)
		{
			for (new x = 0; x < LOG_HIT_NUM; x++)
			{
				round_stats[x] += weapon_stats[client][i][x];
			}
		}
		Log2Game("\"round_stats\" (player \"%s\") (shots \"%d\") (hits \"%d\") (kills \"%d\") (headshots \"%d\") (tks \"%d\") (damage \"%d\") (deaths \"%d\") (head \"%d\") (chest \"%d\") (stomach \"%d\") (leftarm \"%d\") (rightarm \"%d\") (leftleg \"%d\") (rightleg \"%d\") (generic \"%d\")", log_string, round_stats[LOG_HIT_SHOTS], round_stats[LOG_HIT_HITS], round_stats[LOG_HIT_KILLS], round_stats[LOG_HIT_HEADSHOTS], round_stats[LOG_HIT_TEAMKILLS], round_stats[LOG_HIT_DAMAGE], round_stats[LOG_HIT_DEATHS], round_stats[LOG_HIT_HEAD], round_stats[LOG_HIT_CHEST], round_stats[LOG_HIT_STOMACH], round_stats[LOG_HIT_LEFTARM], round_stats[LOG_HIT_RIGHTARM], round_stats[LOG_HIT_LEFTLEG], round_stats[LOG_HIT_RIGHTLEG], round_stats[LOG_HIT_GENERIC]);
		ResetPlayerStats(client);
	}
}

/* LogClutchStats */

LogClutchStats(client)
{
	if (IsClientInGame(client) && GetClientTeam(client) > 1)
	{
		if (clutch_stats[client][CLUTCH_LAST] == 1)
		{
			new String:log_string[256];
			CS_GetLogString(client, log_string, sizeof(log_string));
			Log2Game("\"player_clutch\" (player \"%s\") (versus \"%d\") (frags \"%d\") (bomb_planted \"%d\") (won \"%d\")", log_string, clutch_stats[client][CLUTCH_VERSUS], clutch_stats[client][CLUTCH_FRAGS], g_planted, clutch_stats[client][CLUTCH_WON]);
			clutch_stats[client][CLUTCH_LAST] = 0;
			clutch_stats[client][CLUTCH_VERSUS] = 0;
			clutch_stats[client][CLUTCH_FRAGS] = 0;
			clutch_stats[client][CLUTCH_WON] = 0;
		}
	}
}

/* GetWeaponIndex */

GetWeaponIndex(const String:weapon[])
{
	for (new i = 0; i < NUM_WEAPONS; i++)
	{
		if (StrEqual(weapon, weapon_list[i], false))
		{
			return i;
		}
	}
	return -1;
}

/* Event_ServerCvar */

public Action:Event_ServerCvar(Handle:event, const String:name[], bool:dontBroadcast)
{
	if (GetConVarBool(g_h_cvar_hide))
	{
		SetEventBroadcast(event, true);
	}
	return Plugin_Continue;
}

stock CloseSpectatorPanels(client)
{
	if (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client))
	{
		new team = GetClientTeam(client);
		if (team <= 1 || !IsPlayerAlive(client))
		{
			return;
		}

		new Handle:kv = CreateKeyValues("data");

		ShowVGUIPanel(client, "specgui", kv, false);
		ShowVGUIPanel(client, "specmenu", kv, false);
		ShowVGUIPanel(client, "overview", kv, false);
		CloseHandle(kv);

		if (IsPlayerAlive(client))
		{
			if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
			{
				SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
			}
			if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
			{
				SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", -1);
			}
		}
	}
}

public Action:Timer_DelayedClosePanels(Handle:timer, any:userid)
{
	return Plugin_Stop;
}

stock ScheduleCloseSpectatorPanels(client)
{
	if (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client))
	{
		CloseSpectatorPanels(client);
	}
}

public Action:Hook_VGUIMenuWarmup(UserMsg:msg_id, Handle:bf, const players[], playersNum, bool:reliable, bool:init)
{
	decl String:menuName[32];
	BfReadString(bf, menuName, sizeof(menuName));
	new bool:bShow = bool:BfReadByte(bf);

	if (StrEqual(menuName, "specgui", false) || StrEqual(menuName, "specmenu", false) || StrEqual(menuName, "overview", false))
	{
		if (!bShow)
		{
			return Plugin_Continue;
		}

		if (playersNum > 0)
		{
			new client = players[0];
			if (client > 0 && client <= MaxClients && IsClientInGame(client))
			{
				if (GetClientTeam(client) == 1)
				{
					return Plugin_Continue;
				}

				if (IsPlayerAlive(client))
				{
					return Plugin_Handled;
				}
			}
		}
	}
	return Plugin_Continue;
}

/* MessageHandler */

public Action:MessageHandler(UserMsg:msg_id, Handle:bf, const players[], playersNum, bool:reliable, bool:init)
{
	new String:msg_name[128];
	GetUserMessageName(msg_id, msg_name, sizeof(msg_name));

	new bool:is_text = StrEqual(msg_name, "TextMsg", false);

	new String:message[256];
	new String:msg[256];

	if (is_text)
	{
		new msg_dest = BfReadByte(bf);
		#pragma unused msg_dest
		BfReadString(bf, message, sizeof(message));
		Format(msg, sizeof(msg), "%s", message);
	}
	else
	{
		BfReadString(bf, message, sizeof(message));
		Format(msg, sizeof(msg), "%s", message[1]);
	}
	TrimString(msg);

	if (!IsActive(0, true))
	{
		return Plugin_Continue;
	}
	if (is_text &&
		(StrContains(msg, "Game_will_restart_in", false) != -1 ||
		 StrContains(msg, "Game will restart in", false) != -1))
	{
		return Plugin_Handled;
	}

	if (GetConVarInt(g_h_damage) != 1 && StrEqual(msg_name, "TextMsg", false))
	{
		if (StrEqual(msg, "Damage Given to \"%s1\" - %s2") || StrEqual(msg, "Damage Taken from \"%s1\" - %s2"))
		{
			if (GetConVarInt(g_h_damage) == 0)
			{
				return Plugin_Handled;
			}
			new String:s1[128];
			new String:s2[128];
			BfReadString(bf, s1, sizeof(s1));
			BfReadString(bf, s2, sizeof(s2));
			ReplaceString(message, sizeof(message), "%s1", s1);
			ReplaceString(message, sizeof(message), "%s2", s2);
		}
		else if (StrEqual(msg, "Player: %s1 - Damage Given") || StrEqual(msg, "Player: %s1 - Damage Taken"))
		{
			if (GetConVarInt(g_h_damage) == 0)
			{
				return Plugin_Handled;
			}
			new String:s1[128];
			BfReadString(bf, s1, sizeof(s1));
			ReplaceString(message, sizeof(message), "%s1", s1);
		}
		else if (StrEqual(msg, "-------------------------"))
		{
			if (GetConVarInt(g_h_damage) == 0)
			{
				return Plugin_Handled;
			}
		}
		else
		{
			return Plugin_Continue;
		}

		for (new i = 0; i < playersNum; i++)
		{
			StrCat(user_damage[players[i]], DMG_MSG_SIZE, message);
		}

		return Plugin_Handled;
	}
	else if (GetConVarBool(g_h_remove_gren_sound) && StrEqual(msg_name, "SendAudio", false))
	{
		PrintToServer("Incoming: %s", message);
		if (StrEqual(message, "Radio.FireInTheHole", false))
		{
			return Plugin_Handled;
		}
	}
	else if (GetConVarBool(g_h_remove_hint_text) && StrEqual(msg_name, "HintText", false))
	{
		if (message[1] == '#' && StrContains(message, "#Hint", false) != 0)
		{
			return Plugin_Handled;
		}
	}
	return Plugin_Continue;
}

/* MenuHandler */

public MenuHandler(Handle:topmenu, TopMenuAction:action, TopMenuObject:object_id, param, String:buffer[], maxlength)
{
	new String:menu_name[256];
	GetTopMenuObjName(topmenu, object_id, menu_name, sizeof(menu_name));
	SetGlobalTransTarget(param);

	if (StrEqual(menu_name, "WarModCommands"))
	{
		if (action == TopMenuAction_DisplayTitle)
		{
			Format(buffer, maxlength, "%t:", "Admin_Menu WarMod Commands");
		}
		else if (action == TopMenuAction_DisplayOption)
		{
			Format(buffer, maxlength, "%t", "Admin_Menu WarMod Commands");
		}
	}
	else if (StrEqual(menu_name, "forcestart"))
	{
		if (action == TopMenuAction_DisplayOption)
		{
			Format(buffer, maxlength, "%t", "Admin_Menu Force Start");
		}
		else if (action == TopMenuAction_SelectOption)
		{
			ForceStart(param, 0);
		}
	}
	else if (StrEqual(menu_name, "readyup"))
	{
		if (action == TopMenuAction_DisplayOption)
		{
			if (g_ready_enabled)
			{
				Format(buffer, maxlength, "%t", "Admin_Menu Disable ReadyUp");
			}
			else
			{
				Format(buffer, maxlength, "%t", "Admin_Menu Enable ReadyUp");
			}
		}
		else if (action == TopMenuAction_SelectOption)
		{
			ReadyToggle(param, 0);
		}
	}
	else if (StrEqual(menu_name, "knife"))
	{
		if (action == TopMenuAction_DisplayOption)
		{
			Format(buffer, maxlength, "%t", "Admin_Menu Knife");
		}
		else if (action == TopMenuAction_SelectOption)
		{
			KnifeOn3(param, 0);
		}
	}
	else if (StrEqual(menu_name, "cancelhalf"))
	{
		if (action == TopMenuAction_DisplayOption)
		{
			Format(buffer, maxlength, "%t", "Admin_Menu Cancel Half");
		}
		else if (action == TopMenuAction_SelectOption)
		{
			NotLive(param, 0);
		}
	}
	else if (StrEqual(menu_name, "cancelmatch"))
	{
		if (action == TopMenuAction_DisplayOption)
		{
			Format(buffer, maxlength, "%t", "Admin_Menu Cancel Match");
		}
		else if (action == TopMenuAction_SelectOption)
		{
			CancelMatch(param, 0);
		}
	}
	else if (StrEqual(menu_name, "forceallready"))
	{
		if (action == TopMenuAction_DisplayOption)
		{
			Format(buffer, maxlength, "%t", "Admin_Menu ForceAllReady");
		}
		else if (action == TopMenuAction_SelectOption)
		{
			ForceAllReady(param, 0);
		}
	}
	else if (StrEqual(menu_name, "forceallunready"))
	{
		if (action == TopMenuAction_DisplayOption)
		{
			Format(buffer, maxlength, "%t", "Admin_Menu ForceAllUnready");
		}
		else if (action == TopMenuAction_SelectOption)
		{
			ForceAllUnready(param, 0);
		}
	}
	else if (StrEqual(menu_name, "toggleactive"))
	{
		if (action == TopMenuAction_DisplayOption)
		{
			if (GetConVarBool(g_h_active))
			{
				Format(buffer, maxlength, "%t", "Admin_Menu Deactivate WarMod");
			}
			else
			{
				Format(buffer, maxlength, "%t", "Admin_Menu Activate WarMod");
			}
		}
		else if (action == TopMenuAction_SelectOption)
		{
			ActiveToggle(param, 0);
		}
	}
}

/* RestartRound */

public Action:RestartRound(Handle:timer, any:delay)
{
	ServerCommand("mp_restartgame %d", delay);
}

/* PrintToChatDelayed */

public Action:PrintToChatDelayed(Handle:timer, Handle:datapack)
{
    decl String:text[128];
    ResetPack(datapack);
    ReadPackString(datapack, text, sizeof(text));
    WM_CPrintToChatAll("%s", text); 
}

/* CheckNames */

public Action:CheckNames(Handle:timer, any:client)
{
	if ((GetConVarBool(g_h_req_names) && g_ready_enabled && !g_live && (StrEqual(g_t_name, DEFAULT_T_NAME, false) || StrEqual(g_ct_name, DEFAULT_CT_NAME, false))) && (!GetConVarBool(g_h_auto_knife) || g_t_had_knife))
	{
		new num_ready;
		for (new i = 1; i <= MaxClients; i++)
		{
			if (g_player_list[i] == PLAYER_READY && IsClientInGame(i) && !IsFakeClient(i))
			{
				num_ready++;
			}
		}
		if (num_ready >= GetConVarInt(g_h_min_ready))
		{
			for (new i = 1; i <= MaxClients; i++)
			{
				if (IsClientInGame(i) && !IsFakeClient(i))
				{
					WM_CPrintToChat(i, "%t", "Names Required");
				}
			}
		}
	}

	return Plugin_Continue;
}

/* Timer_WarmupRespawn */

public Action:Timer_WarmupRespawn(Handle:timer, any:userid)
{
	if (g_live || g_match || g_t_knife) return Plugin_Stop;

	new client = GetClientOfUserId(userid);
	if (client <= 0 || !IsClientInGame(client)) return Plugin_Stop;

	if (g_bAwaitingWarmupClass[client])
	{
		return Plugin_Stop;
	}

	if (HasEntProp(client, Prop_Send, "m_iJoiningState") && GetEntProp(client, Prop_Send, "m_iJoiningState") != 0)
	{
		return Plugin_Stop;
	}

	if (HasEntProp(client, Prop_Send, "m_iClass") && GetEntProp(client, Prop_Send, "m_iClass") == 0)
	{
		return Plugin_Stop;
	}

	if (!IsPlayerAlive(client) && GetClientTeam(client) > 1)
	{
		if (HasEntProp(client, Prop_Send, "m_iJoiningState"))
		{
			SetEntProp(client, Prop_Send, "m_iJoiningState", 0);
		}

		if (HasEntProp(client, Prop_Send, "m_hObserverTarget"))
		{
			SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", -1);
		}
		if (HasEntProp(client, Prop_Send, "m_iObserverMode"))
		{
			SetEntProp(client, Prop_Send, "m_iObserverMode", 0);
		}
		if (HasEntProp(client, Prop_Send, "m_hRagdoll"))
		{
			new ragdoll = GetEntPropEnt(client, Prop_Send, "m_hRagdoll");
			if (ragdoll > 0 && IsValidEntity(ragdoll))
			{
				AcceptEntityInput(ragdoll, "Kill");
			}
			SetEntPropEnt(client, Prop_Send, "m_hRagdoll", -1);
		}

		ScheduleCloseSpectatorPanels(client);

		CS_RespawnPlayer(client);
		CreateTimer(0.3, Timer_SafeStrip, client, TIMER_FLAG_NO_MAPCHANGE);
		GiveSpawnProtection(client);
	}
	return Plugin_Stop;
}

/* Timer_SafeStrip */

public Action:Timer_SafeStrip(Handle:timer, any:client)
{
    if (IsClientInGame(client) && IsPlayerAlive(client))
    {
        CloseSpectatorPanels(client);

        if (CaptainsFightActive() || g_t_knife)
        {
            SetEntData(client, g_i_account, 0);
        }
        else
        {
            SetEntData(client, g_i_account, GetConVarInt(g_h_mp_startmoney));
        }

        if (!g_live)
        {
            if (!CaptainsFightActive())
            {
                new weapon = GetPlayerWeaponSlot(client, 4);
                if (weapon != -1)
                {
                    RemovePlayerItem(client, weapon);
                    AcceptEntityInput(weapon, "Kill");
                }
            }

            if (GetEntProp(client, Prop_Send, "m_bHasDefuser"))
            {
                SetEntProp(client, Prop_Send, "m_bHasDefuser", 0);
            }
        }
    }
}

/* WMVersion */

public Action:WMVersion(client, args)
{
	decl String:prefix[128];
	strcopy(prefix, sizeof(prefix), PREFIX);

	decl String:clean_prefix[128];
	WM_StripColors(prefix, clean_prefix, sizeof(clean_prefix));

	if (client == 0)
	{
		PrintToServer("\"wm_version\" = \"%s\"\n - %s %s", WM_VERSION, clean_prefix, WM_DESCRIPTION);
	}
	else
	{
		PrintToConsole(client, "\"wm_version\" = \"%s\"\n - %s %s", WM_VERSION, clean_prefix, WM_DESCRIPTION);
	}

	return Plugin_Handled;
}

/* CheckAdminForChat */

bool:CheckAdminForChat(client)
{
	new AdminId:aid = GetUserAdmin(client);
	if (aid == INVALID_ADMIN_ID)
	{
		return false;			
	}
	return GetAdminFlag(aid, Admin_Chat, Access_Effective);
}

/* UpdateStatus */

UpdateStatus()
{
	new value;
	if (!g_match)
	{
		if (!g_t_knife)
		{
			if (!g_ready_enabled)
			{
				if (!g_t_had_knife)
				{
					value = 0;
				}
				else
				{
					value = 3;
				}
			}
			else
			{
				if (!g_t_had_knife && GetConVarBool(g_h_auto_knife))
				{
					value = 1;
				}
				else
				{
					value = 4;
				}
			}
		}
		else
		{
			value = 2;
		}
	}
	else
	{
		if (!g_overtime)
		{
			if (!g_live)
			{
				if (!g_ready_enabled)
				{
					if (g_first_half)
					{
						value = 3;
					}
					else
					{
						value = 6;
					}
				}
				else
				{
					if (g_first_half)
					{
						value = 4;
					}
					else
					{
						value = 7;
					}
				}
			}
			else
			{
				if (g_first_half)
				{
					value = 5;
				}
				else
				{
					value = 8;
				}
			}
		}
		else
		{
			if (!g_live)
			{
				if (!g_ready_enabled)
				{
					value = 9;
				}
				else
				{
					value = 10;
				}
			}
			else
			{
				if (g_first_half)
				{
					value = 11 + (g_overtime_count * 2);
				}
				else
				{
					value = 12 + (g_overtime_count * 2);
				}
			}
		}
	}
	SetConVarIntHidden(g_h_status, value);
	return value;
}

/* GetLoserTeam */

GetLoserTeam()
{
	if (GetTTotalScore() > GetCTTotalScore())
	{
		return COUNTER_TERRORIST_TEAM;
	}
	else if (GetTTotalScore() < GetCTTotalScore())
	{
		return TERRORIST_TEAM;
	}
	else return -1;
}

/* GetFrags */

GetFrags(client)
{
	if (g_i_frags != -1 || (g_i_frags = FindDataMapInfo(client, "m_iFrags")) != -1)
	{
		return GetEntData(client, g_i_frags);
	}

	return 0;
}

/* SetFrags */

SetFrags(client, frags)
{
	if (g_i_frags != -1 || (g_i_frags = FindDataMapInfo(client, "m_iFrags")) != -1)
	{
		SetEntData(client, g_i_frags, frags);
	}
}

/* SpecNext */

SpecNext(client, Float:time=0.1)
{
	new client_team = GetClientTeam(client);
	new target = GetEntPropEnt(client, Prop_Send, "m_hObserverTarget");
	new last_target = GetLastTarget(client_team);
	new new_target = -1;
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && GetClientTeam(i) == client_team && IsPlayerAlive(i))
		{
			new_target = i;
			if (new_target > target || target == last_target)
			{
				break;
			}
		}
	}
	if (new_target != -1)
	{
		if (time > 0.1)
		{
			SpecTarget_Delayed(client, new_target, time);
		}
		else
		{
			SpecTarget(client, new_target);
		}
	}
}

/* SpecPrev */

SpecPrev(client, Float:time=0.1)
{
	new client_team = GetClientTeam(client);
	new target = GetEntPropEnt(client, Prop_Send, "m_hObserverTarget");
	new first_target = GetFirstTarget(client_team);
	new last_target = GetLastTarget(client_team);
	new new_target = -1;
	if (target == first_target)
	{
		new_target = last_target;
	}
	else
	{
		for (new i = MaxClients - 1; i >= 1; i--)
		{
			if (IsClientInGame(i) && GetClientTeam(i) == client_team && IsPlayerAlive(i))
			{
				new_target = i;
				if (new_target < target)
				{
					break;
				}
			}
		}
	}
	if (new_target != -1)
	{
		if (time > 0.1)
		{
			SpecTarget_Delayed(client, new_target, time);
		}
		else
		{
			SpecTarget(client, new_target);
		}
	}
}

/* SpecTarget_Delayed */

SpecTarget_Delayed(client, target, Float:time=0.1)
{
	new Handle:dp;
	CreateDataTimer(time, Timer_SpecTarget, dp, TIMER_FLAG_NO_MAPCHANGE);
	WritePackCell(dp, GetClientUserId(client));
	WritePackCell(dp, GetClientUserId(target));	
}

/* Timer_SpecTarget */

public Action:Timer_SpecTarget(Handle:timer, Handle:dp)
{
	ResetPack(dp);
	new client = GetClientOfUserId(ReadPackCell(dp));
	new target = GetClientOfUserId(ReadPackCell(dp));
	
	if (client > 0 && target > 0 && IsClientInGame(client) && IsClientInGame(target))
	{
		SpecTarget(client, target);
	}
}

/* SpecTarget */

SpecTarget(client, target)
{
	SetEntProp(client, Prop_Send, "m_iObserverMode", 4);
	SetEntPropEnt(client, Prop_Send, "m_hObserverTarget", target);

	new Handle:kv = CreateKeyValues("data");
	ShowVGUIPanel(client, "specgui", kv, true);
	CloseHandle(kv);

	RequestFrame(Frame_ShowSpecGUI, GetClientUserId(client));
	CreateTimer(0.15, Timer_SpecTarget2, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

public void Frame_ShowSpecGUI(any userid)
{
	new client = GetClientOfUserId(userid);
	if (client > 0 && IsClientInGame(client) && !IsFakeClient(client) && !IsPlayerAlive(client) && GetClientTeam(client) > 0)
	{
		new Handle:kv = CreateKeyValues("data");
		ShowVGUIPanel(client, "specgui", kv, true);
		CloseHandle(kv);
	}
}

/* Timer_SpecTarget2 */

public Action:Timer_SpecTarget2(Handle:timer, any:userid)
{
	new client = GetClientOfUserId(userid);
	if (client > 0 && IsClientInGame(client) && !IsPlayerAlive(client) && GetClientTeam(client) > 0)
	{
		FakeClientCommand(client, "spec_mode 1");

		new Handle:kv = CreateKeyValues("data");
		ShowVGUIPanel(client, "specgui", kv, true);
		CloseHandle(kv);
	}
	return Plugin_Stop;
}

/* GetLastTarget */

GetLastTarget(team)
{
	new last;
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && GetClientTeam(i) == team && IsPlayerAlive(i))
		{
			last = i;
		}
	}
	return last;
}

/* GetFirstTarget */

GetFirstTarget(team)
{
	new first;
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && GetClientTeam(i) == team && IsPlayerAlive(i))
		{
			first = i;
			break;
		}
	}
	return first;
}

/* OnEntityCreated */

public OnEntityCreated(entity, const String:classname[])
{
	if (!g_live && !g_match && (StrContains(classname, "weapon_") == 0 || StrContains(classname, "item_") == 0))
	{
		g_bCleanWeaponsDirty = true;

		if (StrEqual(classname, "item_defuser"))
		{
			AcceptEntityInput(entity, "Kill");
		}
	}
}

/* Timer_CleanWeapons */

public Action:Timer_CleanWeapons(Handle:timer)
{
	if (g_live)
	{
		g_cleaner_timer = INVALID_HANDLE;
		return Plugin_Stop;
	}

	if (!g_bCleanWeaponsDirty)
	{
		return Plugin_Continue;
	}
	g_bCleanWeaponsDirty = false;

	new max_ents = GetMaxEntities();
	decl String:clsname[64];

	for (new ent = MaxClients + 1; ent <= max_ents; ent++)
	{
		if (IsValidEdict(ent))
		{
			GetEdictClassname(ent, clsname, sizeof(clsname));

			if (StrContains(clsname, "weapon_") == 0 || StrContains(clsname, "item_") == 0)
			{
				if (StrEqual(clsname, "weapon_c4", false))
				{
					continue;
				}
				if (HasEntProp(ent, Prop_Send, "m_hOwnerEntity") && GetEntPropEnt(ent, Prop_Send, "m_hOwnerEntity") == -1)
				{
					if (HasEntProp(ent, Prop_Data, "m_iHammerID") && GetEntProp(ent, Prop_Data, "m_iHammerID") > 0)
					{
						continue;
					}

					RemoveEdict(ent);
				}
			}
		}
	}

	return Plugin_Continue;
}

/* Timer_WarmupHUD */

public Action:Timer_WarmupHUD(Handle:timer)
{
    if (g_live)
    {
        return Plugin_Continue;
    }

    if (!g_t_knife)
    {
        new gamerules = -1;
        while ((gamerules = FindEntityByClassname(gamerules, "cs_gamerules")) != -1)
        {
            if (IsValidEntity(gamerules) && HasEntProp(gamerules, Prop_Send, "m_flRoundStartTime"))
            {
                SetEntPropFloat(gamerules, Prop_Send, "m_flRoundStartTime", GetGameTime());
            }
        }
    }

    new total_players = 0;
    new min_ready = GetConVarInt(g_h_min_ready);

    for (new i_player = 1; i_player <= MaxClients; i_player++)
    {
        if (IsClientInGame(i_player) && !IsFakeClient(i_player) && !IsClientSourceTV(i_player) && GetClientTeam(i_player) >= 1)
        {
            total_players++;
        }
    }

    if (total_players < min_ready)
    {
        new needed = min_ready - total_players;
		
        if (needed != g_last_needed_hud || GetGameTime() - g_fLastHudResend >= 3.0)
        {
            new humans = 0;
            for (new i = 1; i <= MaxClients; i++)
            {
                if (IsClientInGame(i) && !IsFakeClient(i) && !IsClientSourceTV(i))
                {
                    humans++;
                }
            }
            if (humans > 0)
            {
                PrintHintTextToAll("%t", "Not Enough Players", needed);
                g_last_needed_hud = needed;
                g_fLastHudResend = GetGameTime();
            }
        }
    }
    else
    {
        g_last_needed_hud = -1;
        g_fLastHudResend = 0.0;
    }

    return Plugin_Continue;
}

/* Timer_Countdown */

public Action:Timer_Countdown(Handle:timer)
{
	if (g_iCountdown > 0)
	{
		decl String:buffer[64];
		Format(buffer, sizeof(buffer), "%t", "Starting In", g_iCountdown);
		new Handle:panel = CreatePanel();
		SetPanelTitle(panel, buffer);

		for (new i_player = 1; i_player <= MaxClients; i_player++)
		{
			if (IsClientInGame(i_player) && !IsFakeClient(i_player))
			{
				SendPanelToClient(panel, i_player, Handler_DoNothing, 1);
			}
		}
		CloseHandle(panel);

		g_iCountdown--;
		return Plugin_Continue;
	}

	g_hCountdownTimer = INVALID_HANDLE;

	ExecuteLiveOn3(g_bPendingEWar);

	return Plugin_Stop;
}

/* ApplyBreakWarmupSettings */

stock ApplyBreakWarmupSettings()
{
    if (g_live)
    {
        return;
    }

    ServerCommand("exec warmod/ruleset_warmup.cfg");
    ToggleBombSites(false);
}

stock ApplyWarmupSettings(bool:restart)
{
    g_bPendingHalftimeSwap = false;
    g_live = false;
    g_match = false;
    g_t_knife = false;
    g_t_had_knife = false;
    round_end = false;
    g_bRoundFreezeEnded = false;
    for (new i = 1; i <= MaxClients; i++)
    {
        g_bAwaitingWarmupClass[i] = false;
        g_bJoinedMidRound[i] = false;
        g_bSpawnedThisRound[i] = false;
    }
    RemoveAllSpawnProtection();

    g_first_half = true;
    ResetMatchScores();
    g_overtime = false;
    g_overtime_mode = 0;
    g_overtime_count = 0;
    UpdateStatus();   

    ServerCommand("exec warmod/ruleset_warmup.cfg");
    ToggleBombSites(false);

    if (ReadyWarmupShouldAutoEnable())
    {
        ReadySystem(true);
        ReadyChangeAll(false);
    }
    else
    {
        ReadySystem(false);
    }

    if (restart)
    {
        ServerCommand("mp_restartgame 1");
    }

    if (g_cleaner_timer == INVALID_HANDLE)
    {
        g_bCleanWeaponsDirty = true;
        g_cleaner_timer = CreateTimer(3.0, Timer_CleanWeapons, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
    }

    if (g_h_hud_timer == INVALID_HANDLE)
    {
        g_h_hud_timer = CreateTimer(1.0, Timer_WarmupHUD, _, TIMER_REPEAT | TIMER_FLAG_NO_MAPCHANGE);
    }
    CallForwardSafe(g_f_on_warmup);
}

/* Native_SetReadySystem */

public Native_SetReadySystem(Handle:plugin, numParams)
{
    new bool:enable = bool:GetNativeCell(1);

    if (enable && g_t_knife)
    {
        return 0;
    }

    ReadyChangeAll(false);
    SetAllCancelled(false);
    ReadySystem(enable);

    if (enable)
    {
        CheckReady();
    }

    UpdateStatus();
    return 1;
}

/* Native_IsReadySystemEnabled */

public Native_IsReadySystemEnabled(Handle:plugin, numParams)
{
    return g_ready_enabled ? 1 : 0;
}

/* Native_LaunchWarmup */

public Native_LaunchWarmup(Handle:plugin, numParams)
{
    ReadyChangeAll(false);
    SetAllCancelled(false);

    if (ReadyWarmupShouldAutoEnable())
    {
        ReadySystem(true);
        CheckReady();
    }
    else
    {
        ReadySystem(false);
    }

    UpdateStatus();
    CallForwardSafe(g_f_on_launch_warmup);
    return 0;
}

/* Native_ApplyWarmupSettings */

public Native_ApplyWarmupSettings(Handle:plugin, numParams)
{
    ApplyWarmupSettings(true);
    return 0;
}

/* Native_ForceLive */

public Native_ForceLive(Handle:plugin, numParams)
{
    if (!IsActive(0, true))
    {
        return 0;
    }
    SetAllCancelled(false);
    ReadySystem(false);
    LiveOn3(true);
    return 0;
}

/* Native_GetLoserTeam */

public Native_GetLoserTeam(Handle:plugin, numParams)
{
	return GetLoserTeam();
}


/* Native_SetPlayerReady */

public Native_SetPlayerReady(Handle:plugin, numParams)
{
    new client = GetNativeCell(1);
    new bool:ready = bool:GetNativeCell(2);

    if (client <= 0 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client))
    {
        return 0;
    }

    g_player_list[client] = ready ? PLAYER_READY : PLAYER_UNREADY;
    CallForwardSafe2(g_f_on_player_ready, client, ready);
    RefreshAllInfoPanels();

    return 1;
}

/* Native_ShowInfo */

public Native_ShowInfo(Handle:plugin, numParams)
{
    new client = GetNativeCell(1);
    if (client > 0 && client <= MaxClients && IsClientInGame(client))
    {
        ReadyInfoPriv(client);
        return 1;
    }
    return 0;
}

/* Native_IsOvertime */

public Native_IsOvertime(Handle:plugin, numParams)
{
    return _:g_overtime;
}

/* Native_IsMatchLive */

public Native_IsMatchLive(Handle:plugin, numParams)
{
    return (g_match && g_live) ? 1 : 0;
}

/* Native_IsHalfTime */

public Native_IsHalfTime(Handle:plugin, numParams)
{
    return (g_match && !g_live && !g_first_half) ? 1 : 0;
}

/* Native_SetPlayerSpawnedThisRound */

public Native_SetPlayerSpawnedThisRound(Handle:plugin, numParams)
{
    new client = GetNativeCell(1);
    if (client > 0 && client <= MaxClients)
    {
        new bool:spawned = bool:GetNativeCell(2);
        g_bSpawnedThisRound[client] = spawned;
        if (spawned)
        {
            g_bJoinedMidRound[client] = false;
        }
        return 1;
    }
    return 0;
}

/* Native_CancelHalfAutoLive */

public Native_CancelHalfAutoLive(Handle:plugin, numParams)
{
    new cancelled = 0;
    if (g_half_auto_timer != INVALID_HANDLE)
    {
        KillTimer(g_half_auto_timer);
        g_half_auto_timer = INVALID_HANDLE;
        cancelled = 1;
    }
    if (g_h_half_wait_timer != INVALID_HANDLE)
    {
        KillTimer(g_h_half_wait_timer);
        g_h_half_wait_timer = INVALID_HANDLE;
        cancelled = 1;
    }
    return cancelled;
}

/* CS_OnTerminateRound */

public Action:CS_OnTerminateRound(&Float:delay, &CSRoundEndReason:reason)
{
	if (!g_live && !g_match && !g_t_knife) 
	{
		return Plugin_Handled; 
	}

	return Plugin_Continue;
}

stock SyncScoreboardTeamNames()
{
	if (StrEqual(g_t_name, DEFAULT_T_NAME, false))
	{
		CM_SetTeamName(2, "");
	}
	else
	{
		CM_SetTeamName(2, g_t_name);
	}

	if (StrEqual(g_ct_name, DEFAULT_CT_NAME, false))
	{
		CM_SetTeamName(3, "");
	}
	else
	{
		CM_SetTeamName(3, g_ct_name);
	}
}

stock SyncScoreboard()
{
    new t_score = 0;
    new ct_score = 0;

    if (g_match && g_live)
    {
        t_score = GetTTotalScore();
        ct_score = GetCTTotalScore();
    }

    SyncScoreboardTeamNames();

    new ent = -1;
    while ((ent = FindEntityByClassname(ent, "cs_team_manager")) != -1)
    {
        if (IsValidEntity(ent))
        {
            new team = GetEntProp(ent, Prop_Send, "m_iTeamNum");
            if (team == 2)
            {
                if (HasEntProp(ent, Prop_Send, "m_iScore"))
                {
                    SetEntProp(ent, Prop_Send, "m_iScore", t_score);
                }
            }
            else if (team == 3)
            {
                if (HasEntProp(ent, Prop_Send, "m_iScore"))
                {
                    SetEntProp(ent, Prop_Send, "m_iScore", ct_score);
                }
            }
        }
    }
}

/* Timer_SyncScoreboard */

public Action:Timer_SyncScoreboard(Handle:timer)
{
	SyncScoreboard();
	if (g_should_restore_player_scores && g_live)
	{
		RestorePlayerScores();
	}

	return Plugin_Stop;
}

/* Timer_SwapScoreRestore */

public Action:Timer_SwapScoreRestore(Handle:timer)
{
	if (!g_live)
	{
		ZeroPlayerScoreboard();
	}
	return Plugin_Stop;
}

stock SavePlayerScores()
{
	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i))
		{
			if (g_i_frags == -1)
			{
				g_i_frags = FindDataMapInfo(i, "m_iFrags");
			}
			if (g_i_deaths == -1)
			{
				g_i_deaths = FindDataMapInfo(i, "m_iDeaths");
			}

			new k = (g_i_frags != -1) ? GetEntData(i, g_i_frags) : GetEntProp(i, Prop_Data, "m_iFrags");
			new d = (g_i_deaths != -1) ? GetEntData(i, g_i_deaths) : GetEntProp(i, Prop_Data, "m_iDeaths");
			if (k > 0 || d > 0 || g_saved_kills[i] == 0)
			{
				g_saved_kills[i] = k;
				g_saved_deaths[i] = d;
			}
		}
	}
	g_should_restore_player_scores = true;
	SyncScoreboard();
}

stock ZeroPlayerScoreboard()
{
    new player_manager = FindEntityByClassname(-1, "cs_player_manager");

    new bool:pm_has_frags = false;
    new bool:pm_has_kills = false;
    new bool:pm_has_deaths = false;
    if (player_manager != -1 && IsValidEntity(player_manager))
    {
        pm_has_frags = HasEntProp(player_manager, Prop_Send, "m_iFrags");
        pm_has_kills = (!pm_has_frags && HasEntProp(player_manager, Prop_Send, "m_iKills"));
        pm_has_deaths = HasEntProp(player_manager, Prop_Send, "m_iDeaths");
    }

    for (new i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            if (g_i_frags != -1) SetEntData(i, g_i_frags, 0);
            else SetEntProp(i, Prop_Data, "m_iFrags", 0);

            if (g_i_deaths != -1) SetEntData(i, g_i_deaths, 0);
            else SetEntProp(i, Prop_Data, "m_iDeaths", 0);

            if (player_manager != -1 && IsValidEntity(player_manager))
            {
                if (pm_has_frags) SetEntProp(player_manager, Prop_Send, "m_iFrags", 0, _, i);
                else if (pm_has_kills) SetEntProp(player_manager, Prop_Send, "m_iKills", 0, _, i);
                if (pm_has_deaths) SetEntProp(player_manager, Prop_Send, "m_iDeaths", 0, _, i);
            }
        }
    }
}

/* RestorePlayerScores */

stock RestorePlayerScores()
{
	new player_manager = FindEntityByClassname(-1, "cs_player_manager");

	new bool:pm_has_frags = false;
	new bool:pm_has_kills = false;
	new bool:pm_has_deaths = false;
	if (player_manager != -1 && IsValidEntity(player_manager))
	{
		pm_has_frags = HasEntProp(player_manager, Prop_Send, "m_iFrags");
		pm_has_kills = (!pm_has_frags && HasEntProp(player_manager, Prop_Send, "m_iKills"));
		pm_has_deaths = HasEntProp(player_manager, Prop_Send, "m_iDeaths");
	}

	for (new i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i))
		{
			if (g_i_frags != -1)
			{
				SetEntData(i, g_i_frags, g_saved_kills[i]);
			}
			else
			{
				SetEntProp(i, Prop_Data, "m_iFrags", g_saved_kills[i]);
			}
			if (g_i_deaths != -1)
			{
				SetEntData(i, g_i_deaths, g_saved_deaths[i]);
			}
			else
			{
				SetEntProp(i, Prop_Data, "m_iDeaths", g_saved_deaths[i]);
			}

			if (pm_has_frags)
			{
				SetEntProp(player_manager, Prop_Send, "m_iFrags", g_saved_kills[i], _, i);
			}
			else if (pm_has_kills)
			{
				SetEntProp(player_manager, Prop_Send, "m_iKills", g_saved_kills[i], _, i);
			}

			if (pm_has_deaths)
			{
				SetEntProp(player_manager, Prop_Send, "m_iDeaths", g_saved_deaths[i], _, i);
			}
		}
	}
	SyncScoreboard();
}

/* Timer_ThirdRestartScoreInject */

public Action:Timer_ThirdRestartScoreInject(Handle:timer)
{
	return Plugin_Stop;
}

/* Timer_DelayedEndMatch */

public Action:Timer_DelayedEndMatch(Handle:timer)
{
	g_live = false;
	ServerCommand("sv_alltalk 1");

	if (g_match)
	{
		CallForwardSafe(g_f_on_reset_match);
		if (GetConVarBool(g_h_stats_enabled))
		{
			Log2Game("\"match_reset\"");
		}
		new String:end_config[128];
		GetConVarString(g_h_end_config, end_config, sizeof(end_config));
		ServerCommand("exec %s", end_config);
	}

	DisplayEndMatchInfo();

	ApplyWarmupSettings(true);
	g_bWarmupApplied = true;

	CreateTimer(1.0, Timer_ResetMatchAfterEnd, _);
}

/* Timer_ResetMatchAfterEnd */

public Action:Timer_ResetMatchAfterEnd(Handle:timer)
{
	ResetMatch(true);
}

/* DisplayEndMatchInfo */

DisplayEndMatchInfo()
{
	decl String:path[PLATFORM_MAX_PATH];
	BuildPath(Path_SM, path, sizeof(path), "../../cfg/warmod/on_match_end.cfg");

	new Handle:hFile = OpenFile(path, "r");
	if (hFile != INVALID_HANDLE)
	{
		decl String:line[256];
		while (ReadFileLine(hFile, line, sizeof(line)))
		{
			TrimString(line);
			if (strncmp(line, "// endinfo ", 11, false) == 0)
			{
				decl String:info[256];
				strcopy(info, sizeof(info), line[11]);

				CPrintToChatAll("%s", info);
			}
		}

		CloseHandle(hFile);
	}
}

stock WM_StripColors(const String:input[], String:output[], maxlen)
{
    new in_len = strlen(input);
    new out_idx = 0;
    new bool:in_tag = false;

    for (new i = 0; i < in_len && out_idx < maxlen - 1; i++)
    {
        if (input[i] == '{')
        {
            in_tag = true;
            continue;
        }
        if (in_tag)
        {
            if (input[i] == '}')
            {
                in_tag = false;
            }
            continue;
        }
        output[out_idx++] = input[i];
    }
    output[out_idx] = '\0';
}

stock WM_CPrintToChat(client, const String:format[], any:...)
{
    if (client > 0 && IsClientInGame(client))
    {
        decl String:buffer[512];
        SetGlobalTransTarget(client);
        VFormat(buffer, sizeof(buffer), format, 3);

        CPrintToChat(client, "%s %s", PREFIX, buffer);
    }
}

stock WM_CPrintToChatAll(const String:format[], any:...)
{
    decl String:buffer[512];
    for (new i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            SetGlobalTransTarget(i);
            VFormat(buffer, sizeof(buffer), format, 2);
            CPrintToChat(i, "%s %s", PREFIX, buffer);
        }
    }
}

stock WM_PrintToConsole(client, const String:format[], any:...)
{
    decl String:clean_prefix[128];
    WM_StripColors(PREFIX, clean_prefix, sizeof(clean_prefix));

    decl String:buffer[512];
    if (client > 0 && IsClientInGame(client))
    {
        SetGlobalTransTarget(client);
        VFormat(buffer, sizeof(buffer), format, 3);
        PrintToConsole(client, "%s %s", clean_prefix, buffer);
    }
}

stock WM_PrintToServer(const String:format[], any:...)
{
    decl String:clean_prefix[128];
    WM_StripColors(PREFIX, clean_prefix, sizeof(clean_prefix));

    decl String:buffer[512];
    VFormat(buffer, sizeof(buffer), format, 2);

    PrintToServer("%s %s", clean_prefix, buffer);
}

stock CallForwardSafe2(Handle:fwd, any:arg1, any:arg2)
{
    if (fwd != INVALID_HANDLE)
    {
        Call_StartForward(fwd);
        Call_PushCell(arg1);
        Call_PushCell(arg2);
        Call_Finish();
    }
}

stock CallForwardSafe(Handle:fwd)
{
    if (fwd != INVALID_HANDLE)
    {
        Call_StartForward(fwd);
        Call_Finish();
    }
}

stock WM_CReplyToCommand(client, const String:format[], any:...)
{
    decl String:buffer[512];
    SetGlobalTransTarget(client);
    VFormat(buffer, sizeof(buffer), format, 3);

    CReplyToCommand(client, "%s %s", PREFIX, buffer);
}

/* Hook_RadioText */

public Action:Hook_RadioText(UserMsg:msg_id, Handle:bf, const players[], playersNum, bool:reliable, bool:init)
{
    if (!g_active)
    {
        return Plugin_Continue;
    }

    new msg_dest = BfReadByte(bf);
    new client = BfReadByte(bf);

    decl String:msg_name[128];
    BfReadString(bf, msg_name, sizeof(msg_name));

    if (StrEqual(msg_name, "#Game_radio_location", false))
    {
        decl String:player_name[64];
        decl String:location[64];
        decl String:radio_msg[128];

        BfReadString(bf, player_name, sizeof(player_name));
        BfReadString(bf, location, sizeof(location));
        BfReadString(bf, radio_msg, sizeof(radio_msg));

        new Handle:dp;
        CreateDataTimer(0.0, Timer_SendRadioClean, dp, TIMER_FLAG_NO_MAPCHANGE);
        WritePackCell(dp, msg_dest);
        WritePackCell(dp, client);
        WritePackCell(dp, playersNum);
        for (new i = 0; i < playersNum; i++)
        {
            WritePackCell(dp, players[i]);
        }
        WritePackString(dp, player_name);
        WritePackString(dp, radio_msg);

        return Plugin_Handled;
    }

    return Plugin_Continue;
}

/* Timer_SendRadioClean */

public Action:Timer_SendRadioClean(Handle:timer, Handle:dp)
{
    ResetPack(dp);
    new msg_dest = ReadPackCell(dp);
    new client = ReadPackCell(dp);
    new playersNum = ReadPackCell(dp);

    new targets[MAXPLAYERS + 1];
    new count = 0;
    for (new i = 0; i < playersNum; i++)
    {
        new target = ReadPackCell(dp);
        if (target > 0 && target <= MaxClients && IsClientInGame(target))
        {
            targets[count++] = target;
        }
    }

    decl String:player_name[64];
    decl String:radio_msg[128];
    ReadPackString(dp, player_name, sizeof(player_name));
    ReadPackString(dp, radio_msg, sizeof(radio_msg));

    if (count > 0)
    {
        new Handle:new_bf = StartMessage("RadioText", targets, count, USERMSG_RELIABLE|USERMSG_BLOCKHOOKS);
        if (new_bf != INVALID_HANDLE)
        {
            BfWriteByte(new_bf, msg_dest);
            BfWriteByte(new_bf, client);
            BfWriteString(new_bf, "#Game_radio");
            BfWriteString(new_bf, player_name);
            BfWriteString(new_bf, radio_msg);
            EndMessage();
        }
    }

    return Plugin_Stop;
}

/* StartSecondHalf */

StartSecondHalf()
{
	if (ReadyModeHalftimeWaits())
	{
		ReadySystem(true);
		CheckReady();
	}
	else
	{
		if (GetConVarBool(g_h_half_auto_live) && !GetConVarBool(g_h_auto_swap))
		{
			if (g_half_auto_timer != INVALID_HANDLE) KillTimer(g_half_auto_timer);
			g_half_auto_timer = CreateTimer(10.0, Timer_AutoLiveOn3, _, TIMER_FLAG_NO_MAPCHANGE);
		}
		UpdateStatus();
	}
}

/* Timer_FireLO3Forward */

public Action:Timer_FireLO3Forward(Handle:timer)
{
	g_h_lo3_forward_timer = INVALID_HANDLE;
	if (!IsActive(0, true) || !g_match)
	{
		return Plugin_Stop;
	}
	SyncScoreboard();
	CallForwardSafe(g_f_on_lo3);
	return Plugin_Stop;
}

/* Timer_RestoreAllScores */

public Action:Timer_RestoreAllScores(Handle:timer)
{
	g_h_restore_scores_timer = INVALID_HANDLE;
	if (!IsActive(0, true) || !g_match)
	{
		return Plugin_Stop;
	}
	g_live = true;
	g_bRoundFreezeEnded = false;
	round_end = false;
	for (new i = 1; i <= MaxClients; i++)
	{
		g_bSpawnedThisRound[i] = (IsClientInGame(i) && IsPlayerAlive(i));
		g_bJoinedMidRound[i] = false;
	}
	RemoveAllSpawnProtection();

	if (g_should_restore_player_scores)
	{
		RestorePlayerScores();
		SyncScoreboard();
		g_should_restore_player_scores = false;
	}

	if (g_match && !g_t_knife)
	{
		g_t_money = true;
		if (!g_bRound1MoneyShown)
		{
			g_bRound1MoneyShown = true;
			PrintAllTeamsMoney();
		}
	}
	return Plugin_Stop;
}

/* Timer_AutoLiveOn3 */

public Action:Timer_AutoLiveOn3(Handle:timer)
{
    g_half_auto_timer = INVALID_HANDLE;
    if (!IsActive(0, true) || !g_match) return Plugin_Stop;
    SetAllCancelled(false);
    ReadySystem(false);
    LiveOn3(true);
    return Plugin_Stop;
}

/* Timer_HalfWaitChosen */

public Action:Timer_HalfWaitChosen(Handle:timer)
{
	if (!IsActive(0, true) || !g_match || g_live)
	{
		g_h_half_wait_timer = INVALID_HANDLE;
		return Plugin_Stop;
	}

	g_half_wait_ticks++;

	new required = GetConVarInt(g_h_min_ready);
	if (1 > required)
	{
		required = 1;
	}

	new playing = 0;
	new chosen = 0;

	for (new i = 1; MaxClients >= i; i++)
	{
		if (!IsClientInGame(i) || 1 >= GetClientTeam(i)) continue;
		if (IsClientSourceTV(i)) continue;
		if (IsFakeClient(i)) continue;
		playing++;
		if (IsPlayerAlive(i) || (HasEntProp(i, Prop_Send, "m_iClass") && GetEntProp(i, Prop_Send, "m_iClass") > 0))
		{
			chosen++;
			continue;
		}
	}

	if (required > playing) required = playing;

	new hud_min = GetConVarInt(g_h_min_ready);
	if (playing < hud_min)
	{
	    new hud_needed = hud_min - playing;
	    if (hud_needed != g_last_needed_hud || GetGameTime() - g_fLastHudResend >= 3.0)
	    {
	        PrintHintTextToAll("%t", "Not Enough Players", hud_needed);
	        g_last_needed_hud = hud_needed;
	        g_fLastHudResend = GetGameTime();
	    }
	}

	if (playing > 0 && chosen >= required && g_half_wait_ticks >= 10)
	{
		g_h_half_wait_timer = INVALID_HANDLE;
		SetAllCancelled(false);
		ReadySystem(false);
		LiveOn3(true);
		return Plugin_Stop;
	}

	if (g_half_wait_ticks >= 30)
	{
		g_h_half_wait_timer = INVALID_HANDLE;
		SetAllCancelled(false);
		ReadySystem(false);
		LiveOn3(true);
		return Plugin_Stop;
	}

	return Plugin_Continue;
}

/* Spawn Protection */

public OnSpawnProtectionChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (StringToFloat(newVal) <= 0.0)
	{
		RemoveAllSpawnProtection();
	}
}

public OnWarmupRespawnChange(Handle:cvar, const String:oldVal[], const String:newVal[])
{
	if (StringToInt(newVal) == 0)
	{
		RemoveAllSpawnProtection();
	}
}

stock GiveSpawnProtection(client)
{
	if (g_live || g_t_knife)
	{
		return;
	}

	if (g_h_warmup_respawn == INVALID_HANDLE || !GetConVarBool(g_h_warmup_respawn))
	{
		return;
	}

	if (g_h_spawn_protection == INVALID_HANDLE)
	{
		return;
	}

	new Float:duration = GetConVarFloat(g_h_spawn_protection);
	if (duration <= 0.0)
	{
		return;
	}

	if (client <= 0 || client > MaxClients || !IsClientInGame(client) || !IsPlayerAlive(client))
	{
		return;
	}

	new team = GetClientTeam(client);
	if (team != 2 && team != 3)
	{
		return;
	}

	if (g_hSpawnProtectionTimer[client] != INVALID_HANDLE)
	{
		KillTimer(g_hSpawnProtectionTimer[client]);
		g_hSpawnProtectionTimer[client] = INVALID_HANDLE;
	}

	g_bSpawnProtected[client] = true;
	SetEntProp(client, Prop_Data, "m_takedamage", 0, 1);
	if (HasEntProp(client, Prop_Send, "m_takedamage"))
	{
		SetEntProp(client, Prop_Send, "m_takedamage", 0);
	}
	SetEntityRenderMode(client, RENDER_TRANSCOLOR);
	SetEntityRenderColor(client, 0, 0, 0, 180);

	g_hSpawnProtectionTimer[client] = CreateTimer(duration, Timer_EndSpawnProtection, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
}

public Action:Timer_EndSpawnProtection(Handle:timer, any:userid)
{
	new client = GetClientOfUserId(userid);
	if (client > 0 && client <= MaxClients)
	{
		g_hSpawnProtectionTimer[client] = INVALID_HANDLE;
		RemoveSpawnProtection(client);
	}
	return Plugin_Stop;
}

stock RemoveSpawnProtection(client)
{
	if (client <= 0 || client > MaxClients)
	{
		return;
	}

	if (g_hSpawnProtectionTimer[client] != INVALID_HANDLE)
	{
		KillTimer(g_hSpawnProtectionTimer[client]);
		g_hSpawnProtectionTimer[client] = INVALID_HANDLE;
	}

	if (g_bSpawnProtected[client])
	{
		g_bSpawnProtected[client] = false;
		if (IsClientInGame(client))
		{
			SetEntityRenderMode(client, RENDER_NORMAL);
			SetEntityRenderColor(client, 255, 255, 255, 255);
			if (IsPlayerAlive(client))
			{
				SetEntProp(client, Prop_Data, "m_takedamage", 2, 1);
				if (HasEntProp(client, Prop_Send, "m_takedamage"))
				{
					SetEntProp(client, Prop_Send, "m_takedamage", 2);
				}
			}
		}
	}
}

stock RemoveAllSpawnProtection()
{
	for (new i = 1; i <= MaxClients; i++)
	{
		RemoveSpawnProtection(i);
	}
}

public Action:Hook_OnTakeDamage(victim, &attacker, &inflictor, &Float:damage, &damagetype)
{
	if (victim > 0 && victim <= MaxClients && !g_live && !g_t_knife && g_bSpawnProtected[victim])
	{
		if (damage >= 1000.0)
		{
			return Plugin_Continue;
		}

		damage = 0.0;
		return Plugin_Handled;
	}
	return Plugin_Continue;
}
