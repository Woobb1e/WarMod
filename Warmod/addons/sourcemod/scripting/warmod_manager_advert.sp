#pragma semicolon 1

#include <sourcemod>
#include <admin>
#include <morecolors>
#include <clientmod>

#define PL_VERSION      "1.0-warmod"
#define CVAR_DISABLED   "OFF"
#define CVAR_ENABLED    "ON"

#define AD_WARMUP       0
#define AD_MATCH_LIVE   1

#include "advertisements/triggers.sp"

public Plugin myinfo = {
    name        = "Advertisements (WarMod + ClientMod)",
    author      = "Tsunami, Otstrel.ru Team,@kam.mouh",
    description = "Display advertisements for ClientMod during warmup and live match",
    version     = PL_VERSION,
    url         = "http://www.tsunami-productions.nl, http://otstrel.ru"
};

native bool Warmod_IsMatchLive();

public APLRes AskPluginLoad2(Handle myself, bool late, char[] error, int err_max)
{
    MarkNativeAsOptional("Warmod_IsMatchLive");
    return APLRes_Success;
}

new g_iTickrate;
new Handle:g_hAdvertisements[2];
new Handle:g_hCenterAd[MAXPLAYERS + 1];
new Handle:g_hTimer = INVALID_HANDLE;

new Handle:g_hCvarIntervalWarmup = INVALID_HANDLE;
new Handle:g_hCvarIntervalMatchLive = INVALID_HANDLE;

new bool:g_bMatchLive = false;
new bool:g_bAdmins;
new bool:g_bFlags;
new AdminFlag:g_fFlagList[AdminFlags_TOTAL];

static g_iTColors[13][3] = {
    {255, 255, 255}, {255, 0, 0}, {0, 255, 0}, {0, 0, 255},
    {255, 255, 0}, {255, 0, 255}, {0, 255, 255}, {255, 128, 0},
    {255, 0, 128}, {128, 255, 0}, {0, 255, 128}, {128, 0, 255},
    {0, 128, 255}
};

static String:g_sTColors[13][12] = {
    "{WHITE}", "{RED}", "{GREEN}", "{BLUE}",
    "{YELLOW}", "{PURPLE}", "{CYAN}", "{ORANGE}",
    "{PINK}", "{OLIVE}", "{LIME}", "{VIOLET}",
    "{LIGHTBLUE}"
};

new g_iShowCountMax[2];

public OnPluginStart() {
    g_iTickrate = GetTickInterval() ? RoundFloat(1.0 / GetTickInterval()) : 0;

    CreateConVar("sm_advertisements_version", PL_VERSION, 
        "Display advertisements", FCVAR_SPONLY|FCVAR_REPLICATED|FCVAR_NOTIFY);

    g_hCvarIntervalWarmup = CreateConVar("sm_advert_interval_warmup", "90.0", 
        "Amount of seconds between advertisements during warmup.", _, true, 1.0);
    g_hCvarIntervalMatchLive = CreateConVar("sm_advert_interval_match_live", "120.0", 
        "Amount of seconds between advertisements during live match.", _, true, 1.0);

    HookConVarChange(g_hCvarIntervalWarmup, ConVarChange_Interval);
    HookConVarChange(g_hCvarIntervalMatchLive, ConVarChange_Interval);

    RegServerCmd("sm_advertisements_reload", Command_ReloadAds, "Reload the advertisements");

    initTriggers();

    AutoExecConfig(true, "warmod_advert");
}

public OnMapStart() {
    g_TotalRounds = 0;
}

public OnConfigsExecuted() {
    ParseAds();
    g_bMatchLive = IsMatchLive();
    RestartAdTimer();
}

public OnMapEnd() {
    if (g_hTimer != INVALID_HANDLE) {
        KillTimer(g_hTimer);
        g_hTimer = INVALID_HANDLE;
    }

    for (new i = 1; i <= MaxClients; i++) {
        g_hCenterAd[i] = INVALID_HANDLE;
    }
}

public OnClientDisconnect(client) {
    if (client >= 1 && client <= MaxClients && g_hCenterAd[client] != INVALID_HANDLE) {
        KillTimer(g_hCenterAd[client]);
        g_hCenterAd[client] = INVALID_HANDLE;
    }
}

public ConVarChange_Interval(Handle:convar, const String:oldValue[], const String:newValue[]) {
    RestartAdTimer();
}

bool:IsMatchLive() {
    if (GetFeatureStatus(FeatureType_Native, "Warmod_IsMatchLive") == FeatureStatus_Available) {
        return Warmod_IsMatchLive();
    }
    return g_bMatchLive;
}

// WarMod state forwards
public void OnLiveOn3() {
    g_bMatchLive = true;
    RestartAdTimer();
}

public void Warmod_OnWarmup() {
    g_bMatchLive = false;
    RestartAdTimer();
}

public void Warmod_OnLaunchWarmup() {
    g_bMatchLive = false;
    RestartAdTimer();
}

public void OnResetMatch() {
    g_bMatchLive = false;
    RestartAdTimer();
}

public void OnEndMatch() {
    g_bMatchLive = false;
    RestartAdTimer();
}

public void Warmod_OnMatchCancelled() {
    g_bMatchLive = false;
    RestartAdTimer();
}

public void OnHalfTime() {
    g_bMatchLive = false;
    RestartAdTimer();
}

Float:GetCurrentInterval() {
    if (IsMatchLive()) {
        return GetConVarFloat(g_hCvarIntervalMatchLive);
    }
    return GetConVarFloat(g_hCvarIntervalWarmup);
}

RestartAdTimer() {
    if (g_hTimer != INVALID_HANDLE) {
        KillTimer(g_hTimer);
        g_hTimer = INVALID_HANDLE;
    }

    new Float:flInterval = GetCurrentInterval();
    if (flInterval < 1.0) {
        flInterval = 1.0;
    }

    g_hTimer = CreateTimer(flInterval, Timer_DisplayAds, _, TIMER_REPEAT|TIMER_FLAG_NO_MAPCHANGE);
}

public Action:Command_ReloadAds(args) {
    ParseAds();
    RestartAdTimer();
    PrintToServer("[Advertisements] Reloaded advertisement files.");
    return Plugin_Handled;
}

public Handler_DoNothing(Handle:menu, MenuAction:action, param1, param2) {}

public Action:Timer_DisplayAds(Handle:timer) {
    new bool:bLive = IsMatchLive();
    if (bLive != g_bMatchLive) {
        g_bMatchLive = bLive;
        RestartAdTimer();
        return Plugin_Stop;
    }

    new adType = g_bMatchLive ? AD_MATCH_LIVE : AD_WARMUP;
    if (g_hAdvertisements[adType] == INVALID_HANDLE || g_iShowCountMax[adType] <= 0) {
        return Plugin_Continue;
    }

    new Float:fMin;
    new iCurrent = -1;
    new Float:fNextShow;
    new iShowCount;

    KvRewind(g_hAdvertisements[adType]);
    for (new bool:result = KvGotoFirstSubKey(g_hAdvertisements[adType]), i = 0; result; result = KvGotoNextKey(g_hAdvertisements[adType]), i++) {
        fNextShow = KvGetFloat(g_hAdvertisements[adType], "nextshow");
        if (iCurrent < 0 || fNextShow < fMin) {
            fMin = fNextShow;
            iCurrent = i;
        }
    }

    if (iCurrent < 0) {
        return Plugin_Continue;
    }

    KvRewind(g_hAdvertisements[adType]);
    for (new bool:result = KvGotoFirstSubKey(g_hAdvertisements[adType]), i = 0; result && i < iCurrent; result = KvGotoNextKey(g_hAdvertisements[adType]), i++) {
        // Skip to iCurrent
    }

    iShowCount = KvGetNum(g_hAdvertisements[adType], "showcount", 1);
    if (iShowCount < 1) {
        iShowCount = 1;
    }
    fNextShow = KvGetFloat(g_hAdvertisements[adType], "nextshow");
    fNextShow += (g_iShowCountMax[adType] * 1.0) / iShowCount;
    KvSetFloat(g_hAdvertisements[adType], "nextshow", fNextShow);

    decl String:sBuffer[256], String:sFlags[16], String:sText[1024], String:sType[16];

    KvGetString(g_hAdvertisements[adType], "type", sType, sizeof(sType), "S");
    if (sType[0] == '\0') {
        strcopy(sType, sizeof(sType), "S");
    }

    KvGetString(g_hAdvertisements[adType], "text", sText, sizeof(sText));
    KvGetString(g_hAdvertisements[adType], "flags", sFlags, sizeof(sFlags), "none");

    g_bAdmins = StrEqual(sFlags, "");
    g_bFlags  = !StrEqual(sFlags, "none");
    if (g_bFlags) {
        FlagBitsToArray(ReadFlagString(sFlags), g_fFlagList, sizeof(g_fFlagList));
    }

    if (StrContains(sText, "{CURRENTMAP}") != -1) {
        GetCurrentMap(sBuffer, sizeof(sBuffer));
        ReplaceString(sText, sizeof(sText), "{CURRENTMAP}", sBuffer);
    }

    if (StrContains(sText, "{DATE}") != -1) {
        FormatTime(sBuffer, sizeof(sBuffer), "%m/%d/%Y");
        ReplaceString(sText, sizeof(sText), "{DATE}", sBuffer);
    }

    if (StrContains(sText, "{TICKRATE}") != -1) {
        IntToString(g_iTickrate, sBuffer, sizeof(sBuffer));
        ReplaceString(sText, sizeof(sText), "{TICKRATE}", sBuffer);
    }

    if (StrContains(sText, "{TIME}") != -1) {
        FormatTime(sBuffer, sizeof(sBuffer), "%I:%M:%S%p");
        ReplaceString(sText, sizeof(sText), "{TIME}", sBuffer);
    }

    if (StrContains(sText, "{TIME24}") != -1) {
        FormatTime(sBuffer, sizeof(sBuffer), "%H:%M:%S");
        ReplaceString(sText, sizeof(sText), "{TIME24}", sBuffer);
    }

    if (StrContains(sText, "{TIMELEFT}") != -1) {
        Triggers_GetTimeLeft(sBuffer, sizeof(sBuffer));
        ReplaceString(sText, sizeof(sText), "{TIMELEFT}", sBuffer);
    }

    if (StrContains(sText, "{NEXTMAP}") != -1) {
        Triggers_GetNextMap(sBuffer, sizeof(sBuffer));
        ReplaceString(sText, sizeof(sText), "{NEXTMAP}", sBuffer);
    }

    if (StrContains(sText, "\\n") != -1) {
        ReplaceString(sText, sizeof(sText), "\\n", "\n");
    }

    // Convert {team} or {TEAM} to {teamcolor} for MoreColors compatibility
    ReplaceString(sText, sizeof(sText), "{TEAM}", "{teamcolor}", false);
    ReplaceString(sText, sizeof(sText), "{team}", "{teamcolor}", false);

    // Dynamic ConVar placeholders: {BOOL:<cvar>}
    new iStart = StrContains(sText, "{BOOL:");
    while (iStart != -1) {
        new iEnd = StrContains(sText[iStart + 6], "}");
        if (iEnd != -1) {
            decl String:sConVar[64], String:sName[64];
            strcopy(sConVar, iEnd + 1, sText[iStart + 6]);
            Format(sName, sizeof(sName), "{BOOL:%s}", sConVar);

            new Handle:hConVar = FindConVar(sConVar);
            if (hConVar != INVALID_HANDLE) {
                ReplaceString(sText, sizeof(sText), sName, GetConVarBool(hConVar) ? CVAR_ENABLED : CVAR_DISABLED);
            }
        }

        new iStart2 = StrContains(sText[iStart + 1], "{BOOL:") + iStart + 1;
        if (iStart == iStart2) {
            break;
        } else {
            iStart = iStart2;
        }
    }

    // Dynamic ConVar placeholders: {<cvar>}
    iStart = StrContains(sText, "{");
    while (iStart != -1) {
        new iEnd = StrContains(sText[iStart + 1], "}");
        if (iEnd != -1) {
            decl String:sConVar[64], String:sName[64];
            strcopy(sConVar, iEnd + 1, sText[iStart + 1]);
            Format(sName, sizeof(sName), "{%s}", sConVar);

            new Handle:hConVar = FindConVar(sConVar);
            if (hConVar != INVALID_HANDLE) {
                GetConVarString(hConVar, sBuffer, sizeof(sBuffer));
                ReplaceString(sText, sizeof(sText), sName, sBuffer);
            }
        }

        new iStart2 = StrContains(sText[iStart + 1], "{") + iStart + 1;
        if (iStart == iStart2) {
            break;
        } else {
            iStart = iStart2;
        }
    }

    // 1. Say / Chat (S)
    if (StrContains(sType, "S") != -1) {
        for (new i = 1; i <= MaxClients; i++) {
            if (CanShowToClient(i)) {
                PrintClientModChat(i, sText);
            }
        }
    }

    // 2. Dialog (T)
    if (StrContains(sType, "T") != -1) {
        decl String:sTextTmp[1024], String:sColor[16];
        strcopy(sTextTmp, sizeof(sTextTmp), sText);
        new iColor = -1;
        new iPos = BreakString(sTextTmp, sColor, sizeof(sColor));

        for (new i = 0; i < sizeof(g_sTColors); i++) {
            if (StrEqual(sColor, g_sTColors[i])) {
                iColor = i;
                break;
            }
        }

        if (iColor == -1) {
            iPos   = 0;
            iColor = 0;
        }

        new Handle:hKv = CreateKeyValues("Stuff", "title", sTextTmp[iPos]);
        KvSetColor(hKv, "color", g_iTColors[iColor][0], g_iTColors[iColor][1], g_iTColors[iColor][2], 255);
        KvSetNum(hKv,   "level", 1);
        KvSetNum(hKv,   "time",  10);

        for (new i = 1; i <= MaxClients; i++) {
            if (CanShowToClient(i)) {
                CreateDialog(i, hKv, DialogType_Msg);
            }
        }

        CloseHandle(hKv);
    }

    // 3. Center (C), Hint (H), Panel (M)
    if (StrContains(sType, "C") != -1 || StrContains(sType, "H") != -1 || StrContains(sType, "M") != -1) {
        decl String:sPlain[1024];
        strcopy(sPlain, sizeof(sPlain), sText);
        CRemoveTags(sPlain, sizeof(sPlain));

        if (StrContains(sType, "C") != -1) {
            for (new i = 1; i <= MaxClients; i++) {
                if (CanShowToClient(i)) {
                    PrintCenterText(i, "%s", sPlain);

                    if (g_hCenterAd[i] != INVALID_HANDLE) {
                        KillTimer(g_hCenterAd[i]);
                        g_hCenterAd[i] = INVALID_HANDLE;
                    }

                    new Handle:hPack;
                    g_hCenterAd[i] = CreateDataTimer(1.0, Timer_CenterAd, hPack, TIMER_FLAG_NO_MAPCHANGE|TIMER_REPEAT);
                    WritePackCell(hPack, i);
                    WritePackCell(hPack, 0);
                    WritePackString(hPack, sPlain);
                }
            }
        }

        if (StrContains(sType, "H") != -1) {
            for (new i = 1; i <= MaxClients; i++) {
                if (CanShowToClient(i)) {
                    PrintHintText(i, "%s", sPlain);
                }
            }
        }

        if (StrContains(sType, "M") != -1) {
            new Handle:hPl = CreatePanel();
            DrawPanelText(hPl, sPlain);
            DrawPanelText(hPl, " ");
            DrawPanelItem(hPl, "Exit");

            for (new i = 1; i <= MaxClients; i++) {
                if (CanShowToClient(i)) {
                    SendPanelToClient(hPl, i, Handler_DoNothing, 10);
                }
            }

            CloseHandle(hPl);
        }
    }

    return Plugin_Continue;
}

stock PrintClientModChat(client, const String:message[]) {
    decl String:sBuffer[1024];
    strcopy(sBuffer, sizeof(sBuffer), message);

    decl String:sLines[16][256];
    new count = ExplodeString(sBuffer, "\n", sLines, sizeof(sLines), sizeof(sLines[]));

    for (new i = 0; i < count; i++) {
        TrimString(sLines[i]);
        if (sLines[i][0] != '\0') {
            CPrintToChatEx(client, client, "%s", sLines[i]);
        }
    }
}

public Action:Timer_CenterAd(Handle:timer, Handle:pack) {
    decl String:sText[256];
    ResetPack(pack);
    new iClient = ReadPackCell(pack);
    new iCount  = ReadPackCell(pack);
    ReadPackString(pack, sText, sizeof(sText));

    if (IsClientInGame(iClient) && iCount < 4) {
        PrintCenterText(iClient, "%s", sText);
        ResetPack(pack);
        WritePackCell(pack, iClient);
        WritePackCell(pack, iCount + 1);
        WritePackString(pack, sText);
        return Plugin_Continue;
    }

    g_hCenterAd[iClient] = INVALID_HANDLE;
    return Plugin_Stop;
}

ParseAds() {
    ParseAdFile(AD_WARMUP, "configs/warmod_manager/advert_warmup.txt");
    ParseAdFile(AD_MATCH_LIVE, "configs/warmod_manager/advert_match_live.txt");
}

ParseAdFile(adType, const String:relativePath[]) {
    g_iShowCountMax[adType] = 0;

    if (g_hAdvertisements[adType] != INVALID_HANDLE) {
        CloseHandle(g_hAdvertisements[adType]);
        g_hAdvertisements[adType] = INVALID_HANDLE;
    }

    decl String:sPath[PLATFORM_MAX_PATH];
    BuildPath(Path_SM, sPath, sizeof(sPath), "%s", relativePath);

    if (!FileExists(sPath)) {
        LogError("[Advertisements] File not found: %s", sPath);
        return;
    }

    new Handle:kv = CreateKeyValues("Advertisements");
    if (!FileToKeyValues(kv, sPath)) {
        CloseHandle(kv);
        LogError("[Advertisements] Could not parse KeyValues from file: %s", sPath);
        return;
    }

    g_hAdvertisements[adType] = kv;

    new Handle:hWeights   = CreateArray();
    new Handle:hCounts    = CreateArray();
    new Handle:hCountsTmp = CreateArray();

    KvRewind(kv);
    for (new bool:result = KvGotoFirstSubKey(kv); result; result = KvGotoNextKey(kv)) {
        new iShowCount = KvGetNum(kv, "showcount", 1);
        if (iShowCount < 1) {
            iShowCount = 1;
            KvSetNum(kv, "showcount", 1);
        }
        g_iShowCountMax[adType] += iShowCount;

        new index = FindValueInArray(hWeights, iShowCount);
        if (index == -1) {
            PushArrayCell(hWeights, iShowCount);
            PushArrayCell(hCounts, 1);
            PushArrayCell(hCountsTmp, 0);
        } else {
            SetArrayCell(hCounts, index, GetArrayCell(hCounts, index) + 1);
        }
    }

    if (g_iShowCountMax[adType] > 0) {
        KvRewind(kv);
        for (new bool:result = KvGotoFirstSubKey(kv); result; result = KvGotoNextKey(kv)) {
            new iShowCount = KvGetNum(kv, "showcount", 1);
            if (iShowCount < 1) {
                iShowCount = 1;
            }

            new index = FindValueInArray(hWeights, iShowCount);
            new iCountTmp = GetArrayCell(hCountsTmp, index);
            new iCount    = GetArrayCell(hCounts, index);
            new Float:fNextShow = iCountTmp * (g_iShowCountMax[adType] * 1.0 / (iShowCount * iCount));
            SetArrayCell(hCountsTmp, index, iCountTmp + 1);
            KvSetFloat(kv, "nextshow", fNextShow);
        }
    }

    CloseHandle(hWeights);
    CloseHandle(hCounts);
    CloseHandle(hCountsTmp);
}

bool:HasFlag(iClient, AdminFlag:fFlagList[AdminFlags_TOTAL]) {
    new iFlags = GetUserFlagBits(iClient);
    if (iFlags & ADMFLAG_ROOT) {
        return true;
    }

    for (new i = 0; i < sizeof(fFlagList); i++) {
        if (iFlags & FlagToBit(fFlagList[i])) {
            return true;
        }
    }

    return false;
}

bool:CanShowToClient(client) {
    if (client < 1 || client > MaxClients || !IsClientInGame(client) || IsFakeClient(client)) {
        return false;
    }

    // Only allow ClientMod clients
    if (!CM_IsClientModUser(client, true)) {
        return false;
    }

    if (g_bAdmins && !(GetUserFlagBits(client) & (ADMFLAG_GENERIC | ADMFLAG_ROOT))) {
        return false;
    }

    if (g_bFlags && !HasFlag(client, g_fFlagList)) {
        return false;
    }

    return true;
}
