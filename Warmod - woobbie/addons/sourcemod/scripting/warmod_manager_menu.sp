
#pragma semicolon 1

#include <sourcemod>
#include <sdktools>

#pragma newdecls required

#define PLUGIN_VERSION  "1.2.7"
#define MODE_WARMOD     0
#define MODE_MIX        1
#define DISC_5V5        0
#define DISC_2V2        1
#define DISC_1V1        2
#define ROUNDS_15       0
#define ROUNDS_12       1
#define ROUNDS_9        2
#define ROUNDS_6        3

int     g_iMode;
int     g_iDiscipline;
int     g_iRounds;

char    g_sConfigPath[PLATFORM_MAX_PATH];

native bool Warmod_SetReadySystem(bool enable);
native void Warmod_LaunchWarmup();
native void Warmod_ApplyWarmupSettings();

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    MarkNativeAsOptional("Warmod_SetReadySystem");
    MarkNativeAsOptional("Warmod_LaunchWarmup");
    MarkNativeAsOptional("Warmod_ApplyWarmupSettings");
    return APLRes_Success;
}

public Plugin myinfo = {

    name        = "WarMod Manager - Menu",
    author      = "Woobbie",
    description = "Match type menu for WarMod",
    version     = PLUGIN_VERSION,
    url         = "https://github.com/Woobb1e"

};

public void OnPluginStart() {
    LoadTranslations("warmod_manager/menus");

    build_config_path();
    load_settings();

    RegAdminCmd("sm_warmix", cmd_warmix, ADMFLAG_CUSTOM1, "Open WarMod Manager menu");
    RegConsoleCmd("warmix", cmd_warmix, "Open WarMod Manager menu");
    RegAdminCmd("sm_wm", cmd_warmix, ADMFLAG_CUSTOM1, "Open WarMod Manager menu (short)");
    RegConsoleCmd("wm", cmd_warmix, "Open WarMod Manager menu (short)");
    RegAdminCmd("sm_warmix_mode", cmd_admin_mode, ADMFLAG_CUSTOM1, "Set match mode (0=WarMod, 1=Mix)");
    RegAdminCmd("sm_warmix_disc", cmd_admin_discipline, ADMFLAG_CUSTOM1, "Set discipline (0=5v5, 1=2v2, 2=1v1)");
    RegAdminCmd("sm_warmix_rounds", cmd_admin_rounds, ADMFLAG_CUSTOM1, "Set rounds (0=MR15, 1=MR12, 2=MR9, 3=MR6)");
    RegAdminCmd("sm_warmix_loadcfg", cmd_reload_config, ADMFLAG_CUSTOM1, "Reload settings from config file");
    RegAdminCmd("sm_warmix_save", cmd_save_config, ADMFLAG_CUSTOM1, "Save current settings to config file");
    RegAdminCmd("sm_warmix_status", cmd_show_status, ADMFLAG_CUSTOM1, "Show current saved settings");
}

public Action cmd_warmix(int client, int args) {
    if (!is_valid_client(client)) {
        return Plugin_Handled;
    }
    if (!CheckCommandAccess(client, "sm_warmix", ADMFLAG_CUSTOM1, true)) {
        ReplyToCommand(client, "%t", "No_Permission");
        return Plugin_Handled;
    }
    show_main_menu(client);
    return Plugin_Handled;
}

void show_main_menu(int client) {
    Menu menu = new Menu(main_menu_handler, MENU_ACTIONS_ALL);

    char sTitle[128];
    Format(sTitle, sizeof(sTitle), "%T", "Menu_Title", client);
    menu.SetTitle(sTitle);
    menu.ExitButton = true;

    char sItem[64];
    char sValue[32];

    if (g_iMode == MODE_WARMOD)
        Format(sValue, sizeof(sValue), "%T", "Menu_Mode_WarMod", client);
    else
        Format(sValue, sizeof(sValue), "%T", "Menu_Mode_Mix", client);
    Format(sItem, sizeof(sItem), "%T: %s", "Menu_Mode", client, sValue);
    menu.AddItem("mode", sItem);

    if (g_iDiscipline == DISC_5V5)
        Format(sValue, sizeof(sValue), "5v5");
    else if (g_iDiscipline == DISC_2V2)
        Format(sValue, sizeof(sValue), "2v2");
    else
        Format(sValue, sizeof(sValue), "1v1");
    Format(sItem, sizeof(sItem), "%T: %s", "Menu_Discipline", client, sValue);
    menu.AddItem("discipline", sItem);

    if (g_iRounds == ROUNDS_15)
        Format(sValue, sizeof(sValue), "15");
    else if (g_iRounds == ROUNDS_12)
        Format(sValue, sizeof(sValue), "12");
    else if (g_iRounds == ROUNDS_9)
        Format(sValue, sizeof(sValue), "9");
    else
        Format(sValue, sizeof(sValue), "6");
    Format(sItem, sizeof(sItem), "%T: %s", "Menu_Rounds", client, sValue);
    menu.AddItem("rounds", sItem);

    Format(sValue, sizeof(sValue), "%T", "Menu_StartListen", client);
    menu.AddItem("listen", sValue);

    menu.Display(client, 30);
}

public int main_menu_handler(Menu menu, MenuAction action, int param1, int param2) {
    switch (action) {
        case MenuAction_Select: {
            char info[32];
            menu.GetItem(param2, info, sizeof(info));

            if (StrEqual(info, "mode")) {
                g_iMode = (g_iMode + 1) % 2;
                save_settings();
            } else if (StrEqual(info, "discipline")) {
                g_iDiscipline = (g_iDiscipline + 1) % 3;
                save_settings();

                // Apply player requirements immediately so the hostname
                // [Waiting: N] tracks the selected discipline (5v5/2v2/1v1)
                int iPlayers = (g_iDiscipline == DISC_5V5) ? 10 : ((g_iDiscipline == DISC_2V2) ? 4 : 2);
                ServerCommand("wm_max_players %d", iPlayers);
                ServerCommand("wm_min_ready %d", iPlayers);
            } else if (StrEqual(info, "rounds")) {
                g_iRounds = (g_iRounds + 1) % 4;
                save_settings();
                apply_match_settings();
            } else if (StrEqual(info, "listen")) {
                CreateTimer(0.1, timer_apply_and_restart, GetClientUserId(param1), TIMER_FLAG_NO_MAPCHANGE);
                return 0;   // hide menu - no redraw
            }
            reopen_menu(param1);
        }
        case MenuAction_End: {
            delete menu;
        }
    }
    return 0;
}

    void reopen_menu(int client)
    {
        if (is_valid_client(client))
        {
            CreateTimer(0.15, timer_reopen_menu, GetClientUserId(client), TIMER_FLAG_NO_MAPCHANGE);
        }
    }

    public Action timer_reopen_menu(Handle timer, any userid)
    {
        int client = GetClientOfUserId(userid);
        if (is_valid_client(client))
        {
            show_main_menu(client);
        }
        return Plugin_Stop;
    }

    public Action timer_apply_and_restart(Handle timer, any userid)
    {
    int client = GetClientOfUserId(userid);
    if (!is_valid_client(client)) {
        return Plugin_Stop;
    }

    char sConfigFile[64];
    int iRounds = 0;
    int iPlayers = 0;

    if (g_iRounds == ROUNDS_15) {
        iRounds = 15;
        Format(sConfigFile, sizeof(sConfigFile), "warmod/ruleset_mr15.cfg");
    } else if (g_iRounds == ROUNDS_12) {
        iRounds = 12;
        Format(sConfigFile, sizeof(sConfigFile), "warmod/ruleset_mr12.cfg");
    } else if (g_iRounds == ROUNDS_9) {
        iRounds = 9;
        Format(sConfigFile, sizeof(sConfigFile), "warmod/ruleset_mr9.cfg");
    } else {
        iRounds = 6;
        Format(sConfigFile, sizeof(sConfigFile), "warmod/ruleset_mr6.cfg");
    }

    if (g_iDiscipline == DISC_5V5)
        iPlayers = 10;
    else if (g_iDiscipline == DISC_2V2)
        iPlayers = 4;
    else
        iPlayers = 2;

    ServerCommand("wm_match_config %s", sConfigFile);
    ServerCommand("exec %s", sConfigFile);

    // Apply full warmup configuration AFTER the ruleset exec so warmup values
    // (ruleset_warmup.cfg: mp_roundtime 0, mp_buytime 9999, mp_freezetime 0,
    // mp_autokick 0, sv_alltalk 1, $16000) always win over the match config's
    // mp_ settings. Also resets match state and fires Warmod_OnWarmup.
    if (can_control_warmod())
    {
        Warmod_ApplyWarmupSettings();
    }

    // Match settings LAST: ruleset_warmup.cfg resets wm_max_rounds to 0, so
    // re-asserting here guarantees the menu values are the final state.
    ServerCommand("wm_max_rounds %d", iRounds);
    ServerCommand("wm_max_players %d", iPlayers);
    ServerCommand("wm_min_ready %d", iPlayers);
    apply_match_settings();

    // Launch warmup: enable the ready system and show the ready panel
    if (can_control_warmod())
    {
        Warmod_LaunchWarmup();
    }
    else
    {
        ServerCommand("mp_restartgame 1");
    }
    char sMode[16];
    if (g_iMode == MODE_WARMOD)
        strcopy(sMode, sizeof(sMode), "WarMod");
    else
        strcopy(sMode, sizeof(sMode), "Mix");

    // Per-team discipline label (e.g. "5v5", "2v2", "1v1")
    char sDiscipline[8];
    if (g_iDiscipline == DISC_5V5)
        strcopy(sDiscipline, sizeof(sDiscipline), "5v5");
    else if (g_iDiscipline == DISC_2V2)
        strcopy(sDiscipline, sizeof(sDiscipline), "2v2");
    else
        strcopy(sDiscipline, sizeof(sDiscipline), "1v1");

    PrintToChat(client, "\x04<\x01WarMod\x04>\x01 %T", "Menu_Applied", client, sMode, sDiscipline, iRounds);
    return Plugin_Stop;
}

bool can_control_warmod()
{
    return (GetFeatureStatus(FeatureType_Native, "Warmod_SetReadySystem") == FeatureStatus_Available);
}

void apply_match_settings()
{
    if (!LibraryExists("warmod"))
    {
        return;
    }

    int iPlayers = (g_iDiscipline == DISC_5V5) ? 10 : ((g_iDiscipline == DISC_2V2) ? 4 : 2);
    int iRounds  = (g_iRounds == ROUNDS_15) ? 15 : ((g_iRounds == ROUNDS_12) ? 12 : ((g_iRounds == ROUNDS_9) ? 9 : 6));

    ServerCommand("wm_max_players %d", iPlayers);
    ServerCommand("wm_min_ready %d", iPlayers);
    ServerCommand("wm_max_rounds %d", iRounds);
}

public void OnHalfTime()
{
    apply_match_settings();
}

public void OnLiveOn3()
{
    apply_match_settings();
}

public void Warmod_OnWarmup()
{
    apply_match_settings();

    if (can_control_warmod())
    {
        Warmod_SetReadySystem(true);
    }
}

public void OnMapStart()
{
    apply_match_settings();
}

void build_config_path() {
    BuildPath(Path_SM, g_sConfigPath, sizeof(g_sConfigPath), "configs/warmod_manager/menu_settings.cfg");

    // Ensure the directory exists before writing
    char sDir[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, sDir, sizeof(sDir), "configs/warmod_manager");
    if (!DirExists(sDir)) {
        CreateDirectory(sDir, 511);
    }
}

void load_settings() {
    KeyValues kv = new KeyValues("menu_settings");

    if (!kv.ImportFromFile(g_sConfigPath)) {
        // File missing -> create it with current defaults
        save_settings();
    } else {
        g_iMode       = kv.GetNum("mode",       MODE_WARMOD);
        g_iDiscipline = kv.GetNum("discipline", DISC_5V5);
        g_iRounds     = kv.GetNum("rounds",     ROUNDS_15);

        // Clamp to valid ranges so a bad cfg can't break the menu
        if (g_iMode < 0 || g_iMode > 1)
            g_iMode = MODE_WARMOD;
        if (g_iDiscipline < 0 || g_iDiscipline > 2)
            g_iDiscipline = DISC_5V5;
        if (g_iRounds < 0 || g_iRounds > 3)
            g_iRounds = ROUNDS_15;
    }

    delete kv;
}

void save_settings() 
{
    KeyValues kv = new KeyValues("menu_settings");
    kv.SetNum("mode",       g_iMode);
    kv.SetNum("discipline", g_iDiscipline);
    kv.SetNum("rounds",     g_iRounds);
    
    // Ensure we are at the root node before exporting
    kv.Rewind();
    kv.ExportToFile(g_sConfigPath);
    
    delete kv;
}

public Action cmd_admin_mode(int client, int args) {
    if (args < 1) {
        ReplyToCommand(client, "Usage: sm_warmix_mode <0|1>  (0 = WarMod, 1 = Mix)");
        return Plugin_Handled;
    }

    char sArg[8];
    GetCmdArg(1, sArg, sizeof(sArg));
    int iValue = StringToInt(sArg);

    if (iValue < 0 || iValue > 1) {
        ReplyToCommand(client, "Invalid mode. Use 0 (WarMod) or 1 (Mix).");
        return Plugin_Handled;
    }

    g_iMode = iValue;
    save_settings();
    ReplyToCommand(client, "[WarMod Manager] Mode set to %s (saved).", (iValue == MODE_WARMOD) ? "WarMod" : "Mix");
    return Plugin_Handled;
}

public Action cmd_admin_discipline(int client, int args) {
    if (args < 1) {
        ReplyToCommand(client, "Usage: sm_warmix_disc <0|1|2>  (0 = 5v5, 1 = 2v2, 2 = 1v1)");
        return Plugin_Handled;
    }

    char sArg[8];
    GetCmdArg(1, sArg, sizeof(sArg));
    int iValue = StringToInt(sArg);

    if (iValue < 0 || iValue > 2) {
        ReplyToCommand(client, "Invalid discipline. Use 0 (5v5), 1 (2v2) or 2 (1v1).");
        return Plugin_Handled;
    }

    g_iDiscipline = iValue;

    // Apply player requirements immediately so the hostname tracks it too
    int iPlayers = (g_iDiscipline == DISC_5V5) ? 10 : ((g_iDiscipline == DISC_2V2) ? 4 : 2);
    ServerCommand("wm_max_players %d", iPlayers);
    ServerCommand("wm_min_ready %d", iPlayers);

    save_settings();
    ReplyToCommand(client, "[WarMod Manager] Discipline set to %dv%d (saved).", iPlayers / 2, iPlayers / 2);
    return Plugin_Handled;
}

public Action cmd_admin_rounds(int client, int args) {
    if (args < 1) {
        ReplyToCommand(client, "Usage: sm_warmix_rounds <0|1|2|3>  (0 = MR15, 1 = MR12, 2 = MR9, 3 = MR6)");
        return Plugin_Handled;
    }

    char sArg[8];
    GetCmdArg(1, sArg, sizeof(sArg));
    int iValue = StringToInt(sArg);

    if (iValue < 0 || iValue > 3) {
        ReplyToCommand(client, "Invalid rounds. Use 0 (MR15), 1 (MR12), 2 (MR9) or 3 (MR6).");
        return Plugin_Handled;
    }

    g_iRounds = iValue;
    save_settings();

    int iRnd = (iValue == ROUNDS_15) ? 15 : (iValue == ROUNDS_12) ? 12 : (iValue == ROUNDS_9) ? 9 : 6;
    ReplyToCommand(client, "[WarMod Manager] Rounds set to MR%d (saved).", iRnd);
    return Plugin_Handled;
}

public Action cmd_reload_config(int client, int args) {
    load_settings();
    ReplyToCommand(client, "[WarMod Manager] Settings reloaded from config file.");
    return Plugin_Handled;
}

public Action cmd_save_config(int client, int args) {
    save_settings();
    ReplyToCommand(client, "[WarMod Manager] Current settings saved to config file.");
    return Plugin_Handled;
}

public Action cmd_show_status(int client, int args) {
    char sMode[16];
    strcopy(sMode, sizeof(sMode), (g_iMode == MODE_WARMOD) ? "WarMod" : "Mix");

    char sDisc[8];
    strcopy(sDisc, sizeof(sDisc), (g_iDiscipline == DISC_5V5) ? "5v5" : (g_iDiscipline == DISC_2V2) ? "2v2" : "1v1");

    int iRnd = (g_iRounds == ROUNDS_15) ? 15 : (g_iRounds == ROUNDS_12) ? 12 : (g_iRounds == ROUNDS_9) ? 9 : 6;

    ReplyToCommand(client, "[WarMod Manager] Mode: %s | Discipline: %s | Rounds: MR%d", sMode, sDisc, iRnd);
    return Plugin_Handled;
}

bool is_valid_client(int client) {
    return (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client));
}
