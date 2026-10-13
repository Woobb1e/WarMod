#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>

/* Chat prefix */

#define PREFIX "{lightgreen}[{default}LN{lightgreen}]{white}"

public Plugin myinfo = 
{
    name = "WarMod Manager - Ask System",
    author = "insta: @kam.mouh",
    description = "Allows a player to ask a spectator to replace them.",
    version = "1.5",
    url = "https://github.com/kam19m"
};

ConVar g_cvAllowAsk;
ConVar g_cvAskCommand;
int g_iReplaceTarget[MAXPLAYERS + 1];
int g_iClientUserId[MAXPLAYERS + 1];
bool g_bIsMatchLive = false;

public void OnPluginStart()
{
    LoadTranslations("warmod_manager/ask.txt");
    LoadTranslations("core.phrases.txt");

    g_cvAllowAsk = CreateConVar("wm_replace_allow_ask", "1", "Allows a player to ask a spectator to replace him");
    g_cvAskCommand = CreateConVar("wm_replace_ask_command", "ask", "Command to listen to. (ex. !ask, /ask, .ask)");

    AddCommandListener(Command_Say, "say");
    AddCommandListener(Command_Say, "say_team");

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientConnected(i))
        {
            g_iClientUserId[i] = GetClientUserId(i);
        }
    }
}

public int OnLiveOn3() { g_bIsMatchLive = true; return 0; }
public int OnResetMatch() { g_bIsMatchLive = false; return 0; }
public int OnEndMatch() { g_bIsMatchLive = false; return 0; }
public int Warmod_OnWarmup() { g_bIsMatchLive = false; return 0; }
public int Warmod_OnMatchCancelled() { g_bIsMatchLive = false; return 0; }

public void OnClientConnected(int client)
{
    g_iClientUserId[client] = GetClientUserId(client);
}

public void OnClientPutInServer(int client)
{
    g_iClientUserId[client] = GetClientUserId(client);
}

public void OnClientDisconnect(int client)
{
    g_iReplaceTarget[client] = 0;
    
    int userId = g_iClientUserId[client];
    g_iClientUserId[client] = 0;

    if (userId == 0 && IsClientConnected(client))
    {
        userId = GetClientUserId(client);
    }

    if (userId > 0)
    {
        for (int i = 1; i <= MaxClients; i++)
        {
            if (g_iReplaceTarget[i] == userId)
            {
                g_iReplaceTarget[i] = 0;
            }
        }
    }
}

public Action Command_Say(int client, const char[] command, int args)
{
    if (client == 0 || !IsClientInGame(client))
        return Plugin_Continue;

    char text[32];
    GetCmdArgString(text, sizeof(text));
    StripQuotes(text);

    char askCmd[32];
    g_cvAskCommand.GetString(askCmd, sizeof(askCmd));

    char checkCmd[32], checkCmd2[32], checkCmd3[32];
    Format(checkCmd, sizeof(checkCmd), "!%s", askCmd);
    Format(checkCmd2, sizeof(checkCmd2), "/%s", askCmd);
    Format(checkCmd3, sizeof(checkCmd3), ".%s", askCmd);

    if (StrEqual(text, askCmd, false) || StrEqual(text, checkCmd, false) || StrEqual(text, checkCmd2, false) || StrEqual(text, checkCmd3, false)
        || StrEqual(text, "replace", false) || StrEqual(text, "!replace", false) || StrEqual(text, "/replace", false) || StrEqual(text, ".replace", false))
    {
        if (!g_bIsMatchLive)
        {
            WM_CPrintToChat(client, "%t", "Match not live");
            return Plugin_Handled;
        }

        if (!g_cvAllowAsk.BoolValue)
        {
            WM_CPrintToChat(client, "%t", "Feature disabled");
            return Plugin_Handled;
        }

        int team = GetClientTeam(client);
        if (team > 1) 
        {
            AttemptAsk(client);
        }
    }
    return Plugin_Continue;
}

void AttemptAsk(int client)
{
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_iReplaceTarget[i] == GetClientUserId(client))
        {
            WM_CPrintToChat(client, "%t", "Already asking");
            return;
        }
    }

    int spectators = 0;
    int availableSpectators = 0;

    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1)
        {
            spectators++;
            if (g_iReplaceTarget[i] == 0)
            {
                availableSpectators++;
            }
        }
    }

    if (spectators == 0)
    {
        WM_CPrintToChat(client, "%t", "No spectators available");
        return;
    }

    Menu menu = new Menu(Handler_AskMenu);
    menu.SetTitle("%T\n ", "SelectSpectator", client);

    char sendAll[64];
    Format(sendAll, sizeof(sendAll), "%T", "Send to all", client);
    menu.AddItem("all", sendAll, (availableSpectators > 0) ? ITEMDRAW_DEFAULT : ITEMDRAW_DISABLED);

    char name[64], id[12];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (i != client && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1)
        {
            GetClientName(i, name, sizeof(name));
            IntToString(GetClientUserId(i), id, sizeof(id));

            if (g_iReplaceTarget[i] != 0)
            {
                char requested[32];
                Format(requested, sizeof(requested), "%T", "Requested", client);
                Format(name, sizeof(name), "%s [%s]", name, requested);
                menu.AddItem(id, name, ITEMDRAW_DISABLED);
            }
            else
            {
                menu.AddItem(id, name);
            }
        }
    }

    menu.Display(client, MENU_TIME_FOREVER);
}

public int Handler_AskMenu(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char info[12];
        menu.GetItem(param2, info, sizeof(info));

        if (StrEqual(info, "all"))
        {
            int askedCount = 0;
            for (int i = 1; i <= MaxClients; i++)
            {
                if (i != param1 && IsClientInGame(i) && !IsFakeClient(i) && GetClientTeam(i) <= 1 && g_iReplaceTarget[i] == 0)
                {
                    SendAskPanel(i, param1, false);
                    askedCount++;
                }
            }

            if (askedCount > 0)
            {
                WM_CPrintToChat(param1, "%t", "Asked all");
            }
            else
            {
                WM_CPrintToChat(param1, "%t", "No spectators available");
            }
            return 0;
        }

        int target = GetClientOfUserId(StringToInt(info));

        if (target == 0 || !IsClientInGame(target))
        {
            WM_CPrintToChat(param1, "%t", "Player left the game");
            AttemptAsk(param1);
            return 0;
        }

        SendAskPanel(target, param1);
    }
    else if (action == MenuAction_End)
    {
        delete menu;
    }
    return 0;
}

void SendAskPanel(int spectator, int asker, bool printChat = true)
{
    g_iReplaceTarget[spectator] = GetClientUserId(asker);
    if (printChat)
    {
        WM_CPrintToChat(asker, "%t", "Asked", spectator);
    }

    Panel panel = new Panel();
    char buffer[128];
    
    Format(buffer, sizeof(buffer), "%T", "Wants you to replace him", spectator, asker);
    panel.SetTitle(buffer);
    panel.DrawText(" ");
    panel.DrawText("-----------------------------");
    
    Format(buffer, sizeof(buffer), "%T", "Accept", spectator);
    panel.DrawItem(buffer);
    
    Format(buffer, sizeof(buffer), "%T", "Decline", spectator);
    panel.DrawItem(buffer);
    
    panel.DrawText("-----------------------------");
    panel.DrawText(" ");
    
    panel.Send(spectator, Handler_AskPanel, 10);
    delete panel;

    CreateTimer(10.0, Timer_AskTimeout, GetClientUserId(spectator));
}

public Action Timer_AskTimeout(Handle timer, any userid)
{
    int client = GetClientOfUserId(userid);
    if (client > 0)
    {
        g_iReplaceTarget[client] = 0;
    }
    return Plugin_Stop;
}

public int Handler_AskPanel(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        int asker = GetClientOfUserId(g_iReplaceTarget[param1]);
        g_iReplaceTarget[param1] = 0;

        if (asker == 0 || !IsClientInGame(asker))
        {
            return 0; 
        }

        if (!g_bIsMatchLive || GetClientTeam(asker) <= 1)
        {
            g_iReplaceTarget[param1] = 0;
            return 0;
        }
        if (param2 == 1) 
        {
            ReplacePlayers(asker, param1);
        }
        else if (param2 == 2) 
        {
            WM_CPrintToChat(asker, "%t", "Declined your request", param1);
        }
    }
    return 0;
}

void ReplacePlayers(int asker, int spectator)
{
    int askerUserId = GetClientUserId(asker);
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_iReplaceTarget[i] == askerUserId)
        {
            g_iReplaceTarget[i] = 0;
        }
    }

    int team = GetClientTeam(asker);
    int frags = GetClientFrags(asker);
    int deaths = GetClientDeaths(asker);
    int money = GetEntProp(asker, Prop_Send, "m_iAccount");
    int playerClass = GetEntProp(asker, Prop_Send, "m_iClass");

    char activeWeapon[64];
    activeWeapon[0] = '\0';
    if (IsPlayerAlive(asker))
    {
        int activeEnt = GetEntPropEnt(asker, Prop_Send, "m_hActiveWeapon");
        if (activeEnt > MaxClients && IsValidEntity(activeEnt))
        {
            GetEdictClassname(activeEnt, activeWeapon, sizeof(activeWeapon));
        }
    }
    CS_SwitchTeam(spectator, team);
    if (HasEntProp(spectator, Prop_Send, "m_iClass"))
    {
        SetEntProp(spectator, Prop_Send, "m_iClass", playerClass);
    }
    if (HasEntProp(spectator, Prop_Data, "m_iFrags"))
    {
        SetEntProp(spectator, Prop_Data, "m_iFrags", frags);
    }
    if (HasEntProp(spectator, Prop_Data, "m_iDeaths"))
    {
        SetEntProp(spectator, Prop_Data, "m_iDeaths", deaths);
    }

    int playerManager = FindEntityByClassname(-1, "cs_player_manager");
    if (playerManager != -1 && IsValidEntity(playerManager))
    {
        if (HasEntProp(playerManager, Prop_Send, "m_iFrags"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iFrags", frags, _, spectator);
        }
        else if (HasEntProp(playerManager, Prop_Send, "m_iKills"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iKills", frags, _, spectator);
        }

        if (HasEntProp(playerManager, Prop_Send, "m_iDeaths"))
        {
            SetEntProp(playerManager, Prop_Send, "m_iDeaths", deaths, _, spectator);
        }
    }
    if (HasEntProp(spectator, Prop_Send, "m_iAccount"))
    {
        SetEntProp(spectator, Prop_Send, "m_iAccount", money);
    }

    if (IsPlayerAlive(asker))
    {
        int health = GetClientHealth(asker);
        int armor = GetClientArmor(asker);
        bool hasHelmet = HasEntProp(asker, Prop_Send, "m_bHasHelmet") && GetEntProp(asker, Prop_Send, "m_bHasHelmet") != 0;

        float vecPos[3], vecAng[3], vecVeloc[3];
        GetClientAbsOrigin(asker, vecPos);
        GetClientEyeAngles(asker, vecAng);
        GetEntPropVector(asker, Prop_Data, "m_vecVelocity", vecVeloc);

        CS_RespawnPlayer(spectator);

        SetEntityHealth(spectator, health);
        if (HasEntProp(spectator, Prop_Send, "m_ArmorValue"))
        {
            SetEntProp(spectator, Prop_Send, "m_ArmorValue", armor);
        }
        if (HasEntProp(spectator, Prop_Send, "m_bHasHelmet"))
        {
            SetEntProp(spectator, Prop_Send, "m_bHasHelmet", hasHelmet ? 1 : 0);
        }
        if (GetClientTeam(asker) == CS_TEAM_CT && HasEntProp(asker, Prop_Send, "m_bHasDefuser") && GetEntProp(asker, Prop_Send, "m_bHasDefuser") != 0)
        {
            if (HasEntProp(spectator, Prop_Send, "m_bHasDefuser"))
            {
                SetEntProp(spectator, Prop_Send, "m_bHasDefuser", 1);
            }
        }
        TeleportEntity(spectator, vecPos, vecAng, vecVeloc);

        char weaponsToGive[32][64];
        int weaponClips[32];
        int weaponAmmoTypes[32];
        int weaponReserves[32];
        int weaponCount = 0;
        
        for (int i = 0; i < 5; i++)
        {
            int wep = GetPlayerWeaponSlot(asker, i);
            while (wep != -1 && weaponCount < 32)
            {
                GetEdictClassname(wep, weaponsToGive[weaponCount], sizeof(weaponsToGive[]));
                
                if (StrEqual(weaponsToGive[weaponCount], "weapon_c4", false))
                {
                    CS_DropWeapon(asker, wep, true, false);
                    wep = GetPlayerWeaponSlot(asker, i);
                    continue;
                }
                weaponClips[weaponCount] = GetEntProp(wep, Prop_Send, "m_iClip1");
                int ammoType = GetEntProp(wep, Prop_Send, "m_iPrimaryAmmoType");
                weaponAmmoTypes[weaponCount] = ammoType;
                
                if (ammoType != -1)
                    weaponReserves[weaponCount] = GetEntProp(asker, Prop_Send, "m_iAmmo", _, ammoType);
                else
                    weaponReserves[weaponCount] = -1;
                    
                weaponCount++;
                
                RemovePlayerItem(asker, wep);
                AcceptEntityInput(wep, "Kill");
                wep = GetPlayerWeaponSlot(asker, i);
            }
        }
        
        for (int i = 0; i < 5; i++)
        {
            int wep = GetPlayerWeaponSlot(spectator, i);
            while (wep != -1)
            {
                RemovePlayerItem(spectator, wep);
                AcceptEntityInput(wep, "Kill");
                wep = GetPlayerWeaponSlot(spectator, i);
            }
        }

        for (int i = 0; i < weaponCount; i++)
        {
            int newWep = GivePlayerItem(spectator, weaponsToGive[i]);
            if (newWep != -1)
            {
                if (weaponClips[i] != -1)
                    SetEntProp(newWep, Prop_Send, "m_iClip1", weaponClips[i]);
                    
                if (weaponAmmoTypes[i] != -1 && weaponReserves[i] != -1)
                    SetEntProp(spectator, Prop_Send, "m_iAmmo", weaponReserves[i], _, weaponAmmoTypes[i]);
            }
        }
        if (activeWeapon[0] != '\0')
        {
            FakeClientCommand(spectator, "use %s", activeWeapon);
        }
    }

    ChangeClientTeam(asker, 1); 

    WM_CPrintToChatAll("%t", "Replaced", spectator, asker);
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

stock void WM_CPrintToChatAll(const char[] format, any ...)
{
    char buffer[512];
    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            SetGlobalTransTarget(i);
            VFormat(buffer, sizeof(buffer), format, 2);
            CPrintToChat(i, "%s %s", PREFIX, buffer);
        }
    }
}
