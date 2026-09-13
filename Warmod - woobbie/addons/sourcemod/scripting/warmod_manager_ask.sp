#pragma semicolon 1
#pragma newdecls required

#include <sourcemod>
#include <sdktools>
#include <cstrike>
#include <clientmod>
#include <clientmod/multicolors>

#define PREFIX "{green}<{default}WarMod{green}>{default}"

public Plugin myinfo = 
{
    name = "WarMod Manager - Ask System",
    author = "insta: @kam.mouh",
    description = "Allows a player to ask a spectator to replace them.",
    version = "1.0",
    url = "https://github.com/kam19m"
};

ConVar g_cvAllowAsk;
ConVar g_cvAskCommand;
int g_iReplaceTarget[MAXPLAYERS + 1];
bool g_bIsMatchLive = false;

public void OnPluginStart()
{
    LoadTranslations("warmod_manager/ask.phrases.txt");
    LoadTranslations("core.phrases.txt");

    g_cvAllowAsk = CreateConVar("wm_replace_allow_ask", "1", "Allows a player to ask a spectator to replace him");
    g_cvAskCommand = CreateConVar("wm_replace_ask_command", "ask", "Command to listen to. (ex. !ask, /ask, .ask)");

    AddCommandListener(Command_Say, "say");
    AddCommandListener(Command_Say, "say_team");
}

public int OnLiveOn3() { g_bIsMatchLive = true; return 0; }
public int OnResetMatch() { g_bIsMatchLive = false; return 0; }
public int OnEndMatch() { g_bIsMatchLive = false; return 0; }
public int Warmod_OnWarmup() { g_bIsMatchLive = false; return 0; }
public int Warmod_OnMatchCancelled() { g_bIsMatchLive = false; return 0; }

public void OnClientDisconnect(int client)
{
    g_iReplaceTarget[client] = 0;
    
    for (int i = 1; i <= MaxClients; i++)
    {
        if (g_iReplaceTarget[i] == GetClientUserId(client))
        {
            g_iReplaceTarget[i] = 0;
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

    if (StrEqual(text, askCmd, false) || StrEqual(text, checkCmd, false) || StrEqual(text, checkCmd2, false) || StrEqual(text, checkCmd3, false))
    {
        if (!g_bIsMatchLive)
        {
            CPrintToChat(client, "%s %T", PREFIX, "Match not live", client);
            return Plugin_Handled;
        }

        if (!g_cvAllowAsk.BoolValue)
        {
            CPrintToChat(client, "%s %T", PREFIX, "Feature disabled", client);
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
    Menu menu = new Menu(Handler_AskMenu);
    menu.SetTitle("%T\n ", "SelectSpectator", client);

    char name[64], id[12];
    int spectators = 0;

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
            spectators++;
        }
    }

    if (spectators == 0)
    {
        delete menu;
        CPrintToChat(client, "%s No spectators available.", PREFIX);
        return;
    }

    menu.Display(client, MENU_TIME_FOREVER);
}

public int Handler_AskMenu(Menu menu, MenuAction action, int param1, int param2)
{
    if (action == MenuAction_Select)
    {
        char userid_str[12];
        menu.GetItem(param2, userid_str, sizeof(userid_str));
        int target = GetClientOfUserId(StringToInt(userid_str));

        if (target == 0 || !IsClientInGame(target))
        {
            CPrintToChat(param1, "%s %T", PREFIX, "Player left the game", param1);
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

void SendAskPanel(int spectator, int asker)
{
    g_iReplaceTarget[spectator] = GetClientUserId(asker);
    CPrintToChat(asker, "%s %T", PREFIX, "Asked", asker, spectator);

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

        if (param2 == 1) 
        {
            ReplacePlayers(asker, param1);
        }
        else if (param2 == 2) 
        {
            CPrintToChat(asker, "%s %T", PREFIX, "Declined your request", asker, param1);
        }
    }
    return 0;
}

void ReplacePlayers(int asker, int spectator)
{
    int team = GetClientTeam(asker);
    int frags = GetClientFrags(asker);
    int deaths = GetClientDeaths(asker);
    int money = GetEntProp(asker, Prop_Send, "m_iAccount");
    int playerClass = GetEntProp(asker, Prop_Send, "m_iClass");

    CS_SwitchTeam(spectator, team);
    SetEntProp(spectator, Prop_Send, "m_iClass", playerClass);
    SetEntProp(spectator, Prop_Data, "m_iFrags", frags);
    SetEntProp(spectator, Prop_Data, "m_iDeaths", deaths);
    SetEntProp(spectator, Prop_Send, "m_iAccount", money);

    if (IsPlayerAlive(asker))
    {
        int health = GetClientHealth(asker);
        int armor = GetClientArmor(asker);
        bool hasHelmet = GetEntProp(asker, Prop_Send, "m_bHasHelmet") != 0;

        float vecPos[3], vecAng[3], vecVeloc[3];
        GetClientAbsOrigin(asker, vecPos);
        GetClientEyeAngles(asker, vecAng);
        GetEntPropVector(asker, Prop_Data, "m_vecVelocity", vecVeloc);

        CS_RespawnPlayer(spectator);

        DataPack pack = new DataPack();
        pack.WriteCell(GetClientUserId(spectator));
        pack.WriteCell(health);
        pack.WriteCell(armor);
        pack.WriteCell(hasHelmet ? 1 : 0);
        pack.WriteFloat(vecPos[0]);
        pack.WriteFloat(vecPos[1]);
        pack.WriteFloat(vecPos[2]);
        pack.WriteFloat(vecAng[0]);
        pack.WriteFloat(vecAng[1]);
        pack.WriteFloat(vecAng[2]);
        pack.WriteFloat(vecVeloc[0]);
        pack.WriteFloat(vecVeloc[1]);
        pack.WriteFloat(vecVeloc[2]);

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
        
        pack.WriteCell(weaponCount);
        for (int i = 0; i < weaponCount; i++)
        {
            pack.WriteString(weaponsToGive[i]);
            pack.WriteCell(weaponClips[i]);
            pack.WriteCell(weaponAmmoTypes[i]);
            pack.WriteCell(weaponReserves[i]);
        }
        
        CreateTimer(0.1, Timer_RestorePlayer, pack, TIMER_DATA_HNDL_CLOSE);
    }

    ChangeClientTeam(asker, 1); 

    for (int i = 1; i <= MaxClients; i++)
    {
        if (IsClientInGame(i) && !IsFakeClient(i))
        {
            CPrintToChat(i, "%s %T", PREFIX, "Replaced", i, spectator, asker);
        }
    }
}

public Action Timer_RestorePlayer(Handle timer, DataPack pack)
{
    pack.Reset();
    int spectator = GetClientOfUserId(pack.ReadCell());
    
    if (spectator == 0 || !IsClientInGame(spectator) || !IsPlayerAlive(spectator))
        return Plugin_Stop;
        
    int health = pack.ReadCell();
    int armor = pack.ReadCell();
    int hasHelmet = pack.ReadCell();
    
    float vecPos[3], vecAng[3], vecVeloc[3];
    vecPos[0] = pack.ReadFloat();
    vecPos[1] = pack.ReadFloat();
    vecPos[2] = pack.ReadFloat();
    vecAng[0] = pack.ReadFloat();
    vecAng[1] = pack.ReadFloat();
    vecAng[2] = pack.ReadFloat();
    vecVeloc[0] = pack.ReadFloat();
    vecVeloc[1] = pack.ReadFloat();
    vecVeloc[2] = pack.ReadFloat();
    
    SetEntityHealth(spectator, health);
    SetEntProp(spectator, Prop_Send, "m_ArmorValue", armor);
    SetEntProp(spectator, Prop_Send, "m_bHasHelmet", hasHelmet);
    TeleportEntity(spectator, vecPos, vecAng, vecVeloc);
    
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
    
    int weaponCount = pack.ReadCell();
    char weaponName[64];
    for (int i = 0; i < weaponCount; i++)
    {
        pack.ReadString(weaponName, sizeof(weaponName));
        int clip1 = pack.ReadCell();
        int ammoType = pack.ReadCell();
        int reserve = pack.ReadCell();
        
        int newWep = GivePlayerItem(spectator, weaponName);
        if (newWep != -1)
        {
            if (clip1 != -1)
                SetEntProp(newWep, Prop_Send, "m_iClip1", clip1);
                
            if (ammoType != -1 && reserve != -1)
                SetEntProp(spectator, Prop_Send, "m_iAmmo", reserve, _, ammoType);
        }
    }
    
    return Plugin_Stop;
}
