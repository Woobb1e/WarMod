#pragma semicolon 1

#include <sourcemod>
#include <sdktools>
#include <clientmod>
#include <clientmod/multicolors>

#pragma newdecls required

#define PLUGIN_VERSION  "1.4.3"
#define MODE_WARMOD     0
#define MODE_MIX        1
#define DISC_1V1        0
#define DISC_2V2        1
#define DISC_3V3        2
#define DISC_5V5        3
#define DISC_6V6        4
#define ROUNDS_15       0
#define ROUNDS_12       1
#define ROUNDS_9        2
#define ROUNDS_6        3


#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{white}"

int     g_iMode;
int     g_iDiscipline;
int     g_iRounds;

char    g_sConfigPath[PLATFORM_MAX_PATH];

ConVar  g_cvMaxPlayers = null;
ConVar  g_cvMinReady = null;
ConVar  g_cvMatchConfig = null;
ConVar  g_cvReadySystem = null;
ConVar  g_cvMaxRounds = null;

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
    RegAdminCmd("sm_warmix_disc", cmd_admin_discipline, ADMFLAG_CUSTOM1, "Set discipline (0=1v1, 1=2v2, 2=3v3, 3=5v5, 4=6v6)");
    RegAdminCmd("sm_warmix_rounds", cmd_admin_rounds, ADMFLAG_CUSTOM1, "Set rounds (0=MR15, 1=MR12, 2=MR9, 3=MR6)");
    RegAdminCmd("sm_warmix_loadcfg", cmd_reload_config, ADMFLAG_CUSTOM1, "Reload settings from config file");
    RegAdminCmd("sm_warmix_save", cmd_save_config, ADMFLAG_CUSTOM1, "Save current settings to config file");
    RegAdminCmd("sm_warmix_status", cmd_show_status, ADMFLAG_CUSTOM1, "Show current saved settings");
}

public void OnMapStart() {
    load_settings();
    apply_menu_settings();
}

public void OnHalfTime() {
    RequestReassert(1.0);
}

public void OnLiveOn3() {
    RequestReassert(1.0);
}

public void Warmod_OnWarmup() {
    apply_menu_settings();
    RequestReassert(1.5);

    if (g_iMode == MODE_WARMOD && can_control_warmod())
    {
        if (core_ready_mode() >= 0)
        {
            Warmod_SetReadySystem(core_ready_mode() > 0);
        }
    }
}

public void OnResetMatch() {
    RequestReassert(1.0);
}

public void OnResetHalf() {
    RequestReassert(1.0);
}

public void OnEndMatch() {
    RequestReassert(1.0);
}

public Action Timer_ReassertSettings(Handle timer) {
    apply_menu_settings();
    return Plugin_Stop;
}

void RequestReassert(float delay = 1.0) {
    CreateTimer(delay, Timer_ReassertSettings, _, TIMER_FLAG_NO_MAPCHANGE);
}

public Action cmd_warmix(int client, int args) {
    if (!is_valid_client(client)) {
        return Plugin_Handled;
    }
    if (!CheckCommandAccess(client, "sm_warmix", ADMFLAG_CUSTOM1, true)) {
        WM_CReplyToCommand(client, "%t", "No_Permission");
        return Plugin_Handled;
    }

    load_settings();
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

    if (g_iDiscipline == DISC_1V1)
        Format(sValue, sizeof(sValue), "1v1");
    else if (g_iDiscipline == DISC_2V2)
        Format(sValue, sizeof(sValue), "2v2");
    else if (g_iDiscipline == DISC_3V3)
        Format(sValue, sizeof(sValue), "3v3");
    else if (g_iDiscipline == DISC_5V5)
        Format(sValue, sizeof(sValue), "5v5");
    else
        Format(sValue, sizeof(sValue), "6v6");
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
            } else if (StrEqual(info, "discipline")) {
                g_iDiscipline = (g_iDiscipline + 1) % 5;
            } else if (StrEqual(info, "rounds")) {
                g_iRounds = (g_iRounds + 1) % 4;
            } else if (StrEqual(info, "listen")) {
                save_settings();
                CreateTimer(0.1, timer_apply_and_restart, GetClientUserId(param1), TIMER_FLAG_NO_MAPCHANGE);
                return 0;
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

    int iRounds = 0;
    int iPlayers = 0;

    if (g_iRounds == ROUNDS_15) {
        iRounds = 15;
    } else if (g_iRounds == ROUNDS_12) {
        iRounds = 12;
    } else if (g_iRounds == ROUNDS_9) {
        iRounds = 9;
    } else {
        iRounds = 6;
    }

    if (g_iDiscipline == DISC_1V1)
        iPlayers = 2;
    else if (g_iDiscipline == DISC_2V2)
        iPlayers = 4;
    else if (g_iDiscipline == DISC_3V3)
        iPlayers = 6;
    else if (g_iDiscipline == DISC_5V5)
        iPlayers = 10;
    else
        iPlayers = 12;

    if (can_control_warmod())
    {
        Warmod_ApplyWarmupSettings();
    }

    apply_menu_settings();
    sync_captains_cvar();
    if (g_cvMaxRounds == null) {
        g_cvMaxRounds = FindConVar("wm_max_rounds");
    }
    if (g_cvMaxRounds != null) {
        g_cvMaxRounds.IntValue = iRounds;
    }

    RequestReassert(1.5);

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

    char sDiscipline[8];
    if (g_iDiscipline == DISC_1V1)
        strcopy(sDiscipline, sizeof(sDiscipline), "1v1");
    else if (g_iDiscipline == DISC_2V2)
        strcopy(sDiscipline, sizeof(sDiscipline), "2v2");
    else if (g_iDiscipline == DISC_3V3)
        strcopy(sDiscipline, sizeof(sDiscipline), "3v3");
    else if (g_iDiscipline == DISC_5V5)
        strcopy(sDiscipline, sizeof(sDiscipline), "5v5");
    else
        strcopy(sDiscipline, sizeof(sDiscipline), "6v6");

    WM_CPrintToChat(client, "%t", "Menu_Applied", sMode, sDiscipline, iRounds);
    return Plugin_Stop;
}

int core_ready_mode()
{
    if (g_cvReadySystem == null) {
        g_cvReadySystem = FindConVar("wm_ready_system");
    }
    return (g_cvReadySystem != null) ? g_cvReadySystem.IntValue : 0;
}

bool can_control_warmod()
{
    return (GetFeatureStatus(FeatureType_Native, "Warmod_SetReadySystem") == FeatureStatus_Available);
}

void apply_menu_settings() {
    int iPlayers;
    if (g_iDiscipline == DISC_1V1)
        iPlayers = 2;
    else if (g_iDiscipline == DISC_2V2)
        iPlayers = 4;
    else if (g_iDiscipline == DISC_3V3)
        iPlayers = 6;
    else if (g_iDiscipline == DISC_5V5)
        iPlayers = 10;
    else
        iPlayers = 12;
    int iRnd = (g_iRounds == ROUNDS_15) ? 15 : (g_iRounds == ROUNDS_12) ? 12 : (g_iRounds == ROUNDS_9) ? 9 : 6;

    char sMatchConfig[64];
    Format(sMatchConfig, sizeof(sMatchConfig), "warmod/ruleset_mr%d.cfg", iRnd);

    if (g_cvMaxPlayers == null) {
        g_cvMaxPlayers = FindConVar("wm_max_players");
    }
    if (g_cvMinReady == null) {
        g_cvMinReady = FindConVar("wm_min_ready");
    }
    if (g_cvMatchConfig == null) {
        g_cvMatchConfig = FindConVar("wm_match_config");
    }

    if (g_cvMaxPlayers != null && g_cvMaxPlayers.IntValue != iPlayers) {
        g_cvMaxPlayers.IntValue = iPlayers;
    }
    if (g_cvMinReady != null && g_cvMinReady.IntValue != iPlayers) {
        g_cvMinReady.IntValue = iPlayers;
    }
    if (g_cvMatchConfig != null) {
        char sCurrent[64];
        g_cvMatchConfig.GetString(sCurrent, sizeof(sCurrent));
        if (!StrEqual(sCurrent, sMatchConfig, false)) {
            g_cvMatchConfig.SetString(sMatchConfig);
        }
    }

}

void sync_captains_cvar() {
    ConVar cvCaptains = FindConVar("wm_captains_enable");
    if (cvCaptains != null) {
        int targetCap = (g_iMode == MODE_MIX) ? 1 : 0;
        if (cvCaptains.IntValue != targetCap) {
            cvCaptains.IntValue = targetCap;
        }
    }
}

void build_config_path() {
    BuildPath(Path_SM, g_sConfigPath, sizeof(g_sConfigPath), "configs/warmod_manager/menu_settings.cfg");

    char sDir[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, sDir, sizeof(sDir), "configs/warmod_manager");
    if (!DirExists(sDir)) {
        CreateDirectory(sDir, 511);
    }
}

void load_settings() {
    KeyValues kv = new KeyValues("menu_settings");

    if (!kv.ImportFromFile(g_sConfigPath)) {

        save_settings();
    } else {
        g_iMode       = kv.GetNum("mode",       MODE_WARMOD);
        g_iDiscipline = kv.GetNum("discipline", DISC_5V5);
        g_iRounds     = kv.GetNum("rounds",     ROUNDS_15);

        if (g_iMode < 0 || g_iMode > 1)
            g_iMode = MODE_WARMOD;
        if (g_iDiscipline < 0 || g_iDiscipline > 4)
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
    
    kv.Rewind();
    kv.ExportToFile(g_sConfigPath);
    
    delete kv;
}

public Action cmd_admin_mode(int client, int args) {
    if (args < 1) {
        WM_CReplyToCommand(client, "%t", "Menu_Usage_Mode");
        return Plugin_Handled;
    }

    char sArg[8];
    GetCmdArg(1, sArg, sizeof(sArg));
    int iValue = StringToInt(sArg);

    if (iValue < 0 || iValue > 1) {
        WM_CReplyToCommand(client, "%t", "Menu_Invalid_Mode");
        return Plugin_Handled;
    }

    g_iMode = iValue;
    save_settings();
    apply_menu_settings();
    sync_captains_cvar();
    WM_CReplyToCommand(client, "%t", "Menu_Mode_Saved", (iValue == MODE_WARMOD) ? "WarMod" : "Mix");
    return Plugin_Handled;
}

public Action cmd_admin_discipline(int client, int args) {
    if (args < 1) {
        WM_CReplyToCommand(client, "%t", "Menu_Usage_Disc");
        return Plugin_Handled;
    }

    char sArg[8];
    GetCmdArg(1, sArg, sizeof(sArg));
    int iValue = StringToInt(sArg);

    if (iValue < 0 || iValue > 4) {
        WM_CReplyToCommand(client, "%t", "Menu_Invalid_Disc");
        return Plugin_Handled;
    }

    g_iDiscipline = iValue;

    save_settings();
    apply_menu_settings();
    int iPlayers;
    if (g_iDiscipline == DISC_1V1)
        iPlayers = 2;
    else if (g_iDiscipline == DISC_2V2)
        iPlayers = 4;
    else if (g_iDiscipline == DISC_3V3)
        iPlayers = 6;
    else if (g_iDiscipline == DISC_5V5)
        iPlayers = 10;
    else
        iPlayers = 12;
    WM_CReplyToCommand(client, "%t", "Menu_Disc_Saved", iPlayers / 2, iPlayers / 2);
    return Plugin_Handled;
}

public Action cmd_admin_rounds(int client, int args) {
    if (args < 1) {
        WM_CReplyToCommand(client, "%t", "Menu_Usage_Rounds");
        return Plugin_Handled;
    }

    char sArg[8];
    GetCmdArg(1, sArg, sizeof(sArg));
    int iValue = StringToInt(sArg);

    if (iValue < 0 || iValue > 3) {
        WM_CReplyToCommand(client, "%t", "Menu_Invalid_Rounds");
        return Plugin_Handled;
    }

    g_iRounds = iValue;
    save_settings();
    apply_menu_settings();

    int iRnd = (iValue == ROUNDS_15) ? 15 : (iValue == ROUNDS_12) ? 12 : (iValue == ROUNDS_9) ? 9 : 6;
    WM_CReplyToCommand(client, "%t", "Menu_Rounds_Saved", iRnd);
    return Plugin_Handled;
}

public Action cmd_reload_config(int client, int args) {
    load_settings();
    apply_menu_settings();
    WM_CReplyToCommand(client, "%t", "Menu_Reloaded");
    return Plugin_Handled;
}

public Action cmd_save_config(int client, int args) {
    save_settings();
    WM_CReplyToCommand(client, "%t", "Menu_Saved");
    return Plugin_Handled;
}

public Action cmd_show_status(int client, int args) {
    char sMode[16];
    strcopy(sMode, sizeof(sMode), (g_iMode == MODE_WARMOD) ? "WarMod" : "Mix");

    char sDisc[8];
    strcopy(sDisc, sizeof(sDisc), (g_iDiscipline == DISC_1V1) ? "1v1" : (g_iDiscipline == DISC_2V2) ? "2v2" : (g_iDiscipline == DISC_3V3) ? "3v3" : (g_iDiscipline == DISC_5V5) ? "5v5" : "6v6");

    int iRnd = (g_iRounds == ROUNDS_15) ? 15 : (g_iRounds == ROUNDS_12) ? 12 : (g_iRounds == ROUNDS_9) ? 9 : 6;

    WM_CReplyToCommand(client, "%t", "Menu_Status", sMode, sDisc, iRnd);
    return Plugin_Handled;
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

stock void WM_CReplyToCommand(int client, const char[] format, any ...)
{
    char buffer[512];
    SetGlobalTransTarget(client);
    VFormat(buffer, sizeof(buffer), format, 3);
    CReplyToCommand(client, "%s %s", PREFIX, buffer);
}

bool is_valid_client(int client) {
    return (client > 0 && client <= MaxClients && IsClientInGame(client) && !IsFakeClient(client));
}
