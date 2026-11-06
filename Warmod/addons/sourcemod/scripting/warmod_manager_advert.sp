#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <clientmod>
#include <clientmod/multicolors>
#include <warmod>

public Plugin myinfo = 
{
	name = "WarMod Manager Advert",
	author = "insta: @kam.mouh",
	description = "Advertisements for WarMod (Warmup & Live)",
	version = "1.2",
	url = "https://github.com/kam19m"
};

ConVar g_cvEnable;
ConVar g_cvInterval;
ConVar g_cvCaptainStatus;

Handle g_hTimer = null;
Handle g_hPrintTimer = null;

ArrayList g_alAdsWarmup;
ArrayList g_alAdsMatch;
ArrayList g_alPrintQueue;

int g_iCurrentAdWarmup = 0;
int g_iCurrentAdMatch = 0;

bool g_bIsMatchLive = false;
bool g_bCaptainFightActive = false;
float g_fCurrentInterval = 0.0;

public void OnPluginStart()
{
	g_cvEnable = CreateConVar("wm_advert_enable", "1", "Enable/Disable the advertisement plugin (1/0)", FCVAR_NONE, true, 0.0, true, 1.0);
	g_cvInterval = CreateConVar("wm_advert_interval", "120.0", "Amount of seconds between advertisements", FCVAR_NONE, true, 1.0);

	AutoExecConfig(true, "warmod_manager_advert");

	g_cvEnable.AddChangeHook(OnConVarChanged);
	g_cvInterval.AddChangeHook(OnConVarChanged);
	
	ConVar cvStatus = FindConVar("wm_status");
	if (cvStatus != null)
	{
		cvStatus.AddChangeHook(OnWMStatusChanged);
	}

	g_cvCaptainStatus = FindConVar("wm_captain_status");
	if (g_cvCaptainStatus != null)
	{
		g_cvCaptainStatus.AddChangeHook(OnCaptainStatusChanged);
	}
	
	g_alAdsWarmup = new ArrayList(ByteCountToCells(1024));
	g_alAdsMatch = new ArrayList(ByteCountToCells(1024));
	g_alPrintQueue = new ArrayList(ByteCountToCells(256));
	
	RegAdminCmd("sm_reloadads", Command_ReloadAds, ADMFLAG_CONFIG, "Reload WarMod Advertisements");
	RegAdminCmd("sm_testad", Command_TestAd, ADMFLAG_CONFIG, "Immediately print the next advertisement (for testing)");
	
	CheckMatchLiveStatus();
	CheckCaptainFightStatus();
	LoadAds();
	StartTimer();
}

public void OnPluginEnd()
{
	if (g_hTimer != null)
	{
		KillTimer(g_hTimer);
		g_hTimer = null;
	}
	if (g_hPrintTimer != null)
	{
		KillTimer(g_hPrintTimer);
		g_hPrintTimer = null;
	}
	delete g_alAdsWarmup;
	delete g_alAdsMatch;
	delete g_alPrintQueue;
}

public void OnMapStart()
{
	CheckMatchLiveStatus();
	CheckCaptainFightStatus();
	LoadAds();
	StartTimer();
}

public void OnAllPluginsLoaded()
{
	if (g_cvCaptainStatus == null)
	{
		g_cvCaptainStatus = FindConVar("wm_captain_status");
		if (g_cvCaptainStatus != null)
		{
			g_cvCaptainStatus.AddChangeHook(OnCaptainStatusChanged);
		}
	}

	CheckCaptainFightStatus();
}

public void OnMapEnd()
{
	if (g_hTimer != null)
	{
		KillTimer(g_hTimer);
		g_hTimer = null;
	}
	if (g_hPrintTimer != null)
	{
		KillTimer(g_hPrintTimer);
		g_hPrintTimer = null;
	}
	g_fCurrentInterval = 0.0;
	g_alPrintQueue.Clear();
}

public void OnConfigsExecuted()
{
	CheckMatchLiveStatus();
	CheckCaptainFightStatus();
	LoadAds();
	StartTimer();
}

public void OnConVarChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	StartTimer();
}

public void OnWMStatusChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	int status = StringToInt(newValue);
	bool wasLive = g_bIsMatchLive;
	g_bIsMatchLive = (status == 5 || status == 8 || status >= 11);
	if (g_bIsMatchLive && !wasLive)
	{
		g_iCurrentAdMatch = 0;
	}
	else if (!g_bIsMatchLive && wasLive)
	{
		g_iCurrentAdWarmup = 0;
	}
}

public void OnCaptainStatusChanged(ConVar convar, const char[] oldValue, const char[] newValue)
{
	SetCaptainFightStatus(StringToInt(newValue));
}

void CheckCaptainFightStatus()
{
	if (g_cvCaptainStatus == null)
	{
		g_cvCaptainStatus = FindConVar("wm_captain_status");
	}

	if (g_cvCaptainStatus != null)
	{
		SetCaptainFightStatus(g_cvCaptainStatus.IntValue);
	}
}

void SetCaptainFightStatus(int status)
{
	bool wasCaptainFightActive = g_bCaptainFightActive;
	g_bCaptainFightActive = (status == 2 || status == 3);

	if (g_bCaptainFightActive && !wasCaptainFightActive)
	{
		g_alPrintQueue.Clear();
		if (g_hPrintTimer != null)
		{
			KillTimer(g_hPrintTimer);
			g_hPrintTimer = null;
		}
	}
}

void CheckMatchLiveStatus()
{
	ConVar cvStatus = FindConVar("wm_status");
	if (cvStatus != null)
	{
		int status = cvStatus.IntValue;
		g_bIsMatchLive = (status == 5 || status == 8 || status >= 11);
	}
	else
	{
		g_bIsMatchLive = false;
	}
}

public Action Command_TestAd(int client, int args)
{
	if (!g_cvEnable.BoolValue)
	{
		ReplyToCommand(client, "[WarMod] Advertisements are disabled via wm_advert_enable 0.");
		return Plugin_Handled;
	}
	
	int countWarmup = g_alAdsWarmup.Length;
	int countMatch = g_alAdsMatch.Length;
	int activeCount = g_bIsMatchLive ? countMatch : countWarmup;
	
	if (activeCount == 0 && countWarmup == 0 && countMatch == 0)
	{
		ReplyToCommand(client, "[WarMod] No advertisements loaded! Check configs/warmod_manager/advert_*.txt.");
		return Plugin_Handled;
	}
	
	PrintNextAdvert();
	ReplyToCommand(client, "[WarMod] Triggered advertisement (state: %s, warmup ads: %d, match ads: %d).",
		g_bIsMatchLive ? "Live" : "Warmup", countWarmup, countMatch);
	return Plugin_Handled;
}

public Action Command_ReloadAds(int client, int args)
{
	g_fCurrentInterval = 0.0;
	LoadAds();
	StartTimer();
	if (client > 0)
	{
		ReplyToCommand(client, "[WarMod] Advertisements reloaded (warmup: %d, match: %d).", g_alAdsWarmup.Length, g_alAdsMatch.Length);
	}
	else
	{
		PrintToServer("[WarMod] Advertisements reloaded (warmup: %d, match: %d).", g_alAdsWarmup.Length, g_alAdsMatch.Length);
	}
	return Plugin_Handled;
}

void LoadAds()
{
	g_alAdsWarmup.Clear();
	g_alAdsMatch.Clear();
	g_alPrintQueue.Clear();
	
	if (g_hPrintTimer != null)
	{
		KillTimer(g_hPrintTimer);
		g_hPrintTimer = null;
	}
	
	g_iCurrentAdWarmup = 0;
	g_iCurrentAdMatch = 0;
	
	char szPathWarmup[PLATFORM_MAX_PATH];
	char szPathMatch[PLATFORM_MAX_PATH];
	
	BuildPath(Path_SM, szPathWarmup, sizeof(szPathWarmup), "configs/warmod_manager/advert_warmup.txt");
	BuildPath(Path_SM, szPathMatch, sizeof(szPathMatch), "configs/warmod_manager/advert_match.txt");
	
	LoadAdFile(szPathWarmup, g_alAdsWarmup);
	LoadAdFile(szPathMatch, g_alAdsMatch);
	
	PrintToServer("[WarMod] Advertisements loaded (warmup: %d, match: %d).", g_alAdsWarmup.Length, g_alAdsMatch.Length);
}

void LoadAdFile(const char[] path, ArrayList list)
{
	if (!FileExists(path))
	{
		LogError("[WarMod] Advertisement file not found: %s", path);
		return;
	}
	
	KeyValues kv = new KeyValues("Advertisements");
	kv.SetEscapeSequences(true);
	
	if (!FileToKeyValues(kv, path) && !kv.ImportFromFile(path))
	{
		LogError("[WarMod] Failed to parse advertisement file: %s", path);
		delete kv;
		return;
	}
	
	char szSection[64];
	kv.GetSectionName(szSection, sizeof(szSection));
	if (!StrEqual(szSection, "Advertisements", false))
	{
		kv.JumpToKey("Advertisements");
	}
	
	if (kv.GotoFirstSubKey())
	{
		do
		{
			char szText[1024];
			kv.GetString("text", szText, sizeof(szText));
			if (szText[0] == '\0')
			{
				kv.GetString("message", szText, sizeof(szText));
			}
			
			if (szText[0] != '\0')
			{
				ReplaceString(szText, sizeof(szText), "\r", "");
				ReplaceString(szText, sizeof(szText), "\\n", "\n");
				list.PushString(szText);
			}
		} while (kv.GotoNextKey());
	}
	
	delete kv;
}

void StartTimer()
{
	if (!g_cvEnable.BoolValue)
	{
		if (g_hTimer != null)
		{
			KillTimer(g_hTimer);
			g_hTimer = null;
		}
		return;
	}
	
	float interval = g_cvInterval.FloatValue;
	if (interval < 1.0)
	{
		interval = 1.0;
	}
	
	if (g_hTimer != null && interval == g_fCurrentInterval)
	{
		return;
	}
	
	if (g_hTimer != null)
	{
		KillTimer(g_hTimer);
		g_hTimer = null;
	}
	
	g_fCurrentInterval = interval;
	g_hTimer = CreateTimer(g_fCurrentInterval, Timer_Advert, _, TIMER_REPEAT);
}

int GetRealClientCount()
{
	int count = 0;
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i))
		{
			count++;
		}
	}
	return count;
}

public Action Timer_Advert(Handle hTimer, any data)
{
	CheckCaptainFightStatus();
	if (g_bCaptainFightActive)
	{
		return Plugin_Continue;
	}

	if (GetRealClientCount() == 0)
	{
		return Plugin_Continue;
	}
	
	PrintNextAdvert();
	return Plugin_Continue;
}

void PrintNextAdvert()
{
	CheckCaptainFightStatus();
	if (!g_cvEnable.BoolValue || g_bCaptainFightActive)
	{
		return;
	}
	
	ArrayList list = g_bIsMatchLive ? g_alAdsMatch : g_alAdsWarmup;
	
	if (list.Length == 0)
	{
		list = g_bIsMatchLive ? g_alAdsWarmup : g_alAdsMatch;
	}
	
	if (list.Length == 0)
	{
		return;
	}
	
	int index;
	if (g_bIsMatchLive && g_alAdsMatch.Length > 0)
	{
		if (g_iCurrentAdMatch >= g_alAdsMatch.Length)
		{
			g_iCurrentAdMatch = 0;
		}
		index = g_iCurrentAdMatch++;
	}
	else
	{
		if (g_iCurrentAdWarmup >= g_alAdsWarmup.Length)
		{
			g_iCurrentAdWarmup = 0;
		}
		index = g_iCurrentAdWarmup++;
	}
	
	char szBuffer[1024];
	list.GetString(index, szBuffer, sizeof(szBuffer));
	PrintAd(szBuffer);
}

void PrintAd(const char[] text)
{
	char szBuffer[1024];
	strcopy(szBuffer, sizeof(szBuffer), text);
	ReplaceString(szBuffer, sizeof(szBuffer), "\r", "");
	ReplaceString(szBuffer, sizeof(szBuffer), "\\n", "\n");
	
	char szLines[16][256];
	int iNumLines = ExplodeString(szBuffer, "\n", szLines, sizeof(szLines), sizeof(szLines[]));
	
	for (int i = 0; i < iNumLines; i++)
	{
		TrimString(szLines[i]);
		if (szLines[i][0] != '\0')
		{
			g_alPrintQueue.PushString(szLines[i]);
		}
	}
	
	if (g_alPrintQueue.Length > 0 && g_hPrintTimer == null)
	{
		ProcessPrintQueue();
		if (g_alPrintQueue.Length > 0)
		{
			g_hPrintTimer = CreateTimer(0.35, Timer_PrintQueue, _, TIMER_REPEAT);
		}
	}
}

void ProcessPrintQueue()
{
	if (g_alPrintQueue.Length == 0)
	{
		return;
	}
	
	char szLine[256];
	g_alPrintQueue.GetString(0, szLine, sizeof(szLine));
	g_alPrintQueue.Erase(0);
	
	for (int i = 1; i <= MaxClients; i++)
	{
		if (IsClientInGame(i) && !IsFakeClient(i))
		{
			CPrintToChatEx(i, i, "%s", szLine);
		}
	}
}

public Action Timer_PrintQueue(Handle timer, any data)
{
	CheckCaptainFightStatus();
	if (g_bCaptainFightActive)
	{
		g_alPrintQueue.Clear();
		g_hPrintTimer = null;
		return Plugin_Stop;
	}

	if (g_alPrintQueue.Length == 0)
	{
		g_hPrintTimer = null;
		return Plugin_Stop;
	}
	
	ProcessPrintQueue();
	
	if (g_alPrintQueue.Length == 0)
	{
		g_hPrintTimer = null;
		return Plugin_Stop;
	}
	
	return Plugin_Continue;
}

public void OnLiveOn3()
{
	g_bIsMatchLive = true;
	g_iCurrentAdMatch = 0;
}

public void Warmod_OnLiveStarting()
{
	g_bIsMatchLive = true;
	g_iCurrentAdMatch = 0;
}

public void OnEndMatch()
{
	g_bIsMatchLive = false;
	g_iCurrentAdWarmup = 0;
}

public void OnResetMatch()
{
	g_bIsMatchLive = false;
	g_iCurrentAdWarmup = 0;
}

public void OnResetHalf()
{
	g_bIsMatchLive = false;
}

public void Warmod_OnWarmup()
{
	g_bIsMatchLive = false;
	g_iCurrentAdWarmup = 0;
}

public void Warmod_OnLaunchWarmup()
{
	g_bIsMatchLive = false;
	g_iCurrentAdWarmup = 0;
}

public void Warmod_OnMatchCancelled()
{
	g_bIsMatchLive = false;
	g_iCurrentAdWarmup = 0;
}
