# WarMod & WarMod Manager

**Version:** 1.5.0  
**Game:** Counter-Strike Source v34  
**SourceMod:** 1.11.0+  

An automatic competitive match system for CS:S v34 servers. Manages ready-up, live matches, halftime, overtime, knife rounds, stats, and demos.

---

## Table of Contents

1. [Features](#features)
2. [Installation](#installation)
3. [Player Commands](#player-commands)
4. [Admin Commands](#admin-commands)
5. [CVar Reference](#cvar-reference)
6. [Cfg File Reference](#cfg-file-reference)
7. [Manager Plugins](#manager-plugins)
8. [Version History](#version-history)

---

## Features

- **Ready System** — Players type `!ready` to ready up, match starts when enough players are ready
- **Live On 3** — 3-2-1 countdown with team swap at halftime
- **Halftime** — Auto-swap teams, score preserved, ready system re-arms
- **Overtime** — Configurable MR3 at $10,000 (or custom)
- **Knife Round** — Optional knife round before match start to pick sides
- **Stats Tracking** — Kills, deaths, headshots, damage, clutch stats
- **Demo Recording** — Auto-records SourceTV demos per match
- **Match Logging** — Logs match results to MySQL or file
- **Dynamic Hostname** — Shows waiting count, score, match state
- **AFK/Leaver Kicks** — Kicks players who don't pick a character at halftime

---

## Installation

### Requirements
- CS:S v34 Dedicated Server
- SourceMod 1.11.0+ (build 6572+)
- MetaMod:Source 1.12.0+

### File Structure
```
cstrike/
├── addons/
│   └── sourcemod/
│       ├── scripting/
│       │   ├── include/
│       │   │   └── warmod.inc
│       │   ├── warmod.sp
│       │   ├── warmod_damage_info.sp
│       │   ├── warmod_manager_menu.sp
│       │   ├── warmod_manager_hostname.sp
│       │   └── warmod_manager_leaver.sp
│       ├── translations/
│       │   ├── warmod.phrases.txt
│       │   └── warmod_manager/
│       │       ├── hostname.txt
│       │       └── menus.txt
│       └── configs/
│           └── warmod_manager/
│               └── menu_settings.cfg
├── cfg/
│   ├── autoexec.cfg
│   ├── server.cfg
│   └── warmod/
│       ├── on_server_start.cfg
│       ├── on_map_load.cfg
│       ├── on_match_lo3.cfg
│       ├── on_match_ko3.cfg
│       ├── on_match_end.cfg
│       ├── ruleset_warmup.cfg
│       ├── ruleset_global.cfg
│       ├── ruleset_mr6.cfg
│       ├── ruleset_mr9.cfg
│       ├── ruleset_mr12.cfg
│       └── ruleset_mr15.cfg
```

### Setup
1. Copy all files to your server maintaining the directory structure
2. Restart the server or run `sm plugins load warmod`
3. Configure `server.cfg` with your desired cvars
4. Type `!warmix` in chat to open the match setup menu

---

## Player Commands

| Command | Description |
|---------|-------------|
| `!ready` / `!r` | Ready up for the match |
| `!unready` / `!ur` | Unready yourself |
| `!info` / `!i` | Show ready status panel |
| `!score` | Show current match score |
| `!warmod` | Show WarMod version info |

---

## Admin Commands

| Command | Description |
|---------|-------------|
| `!warmix` | Open match setup menu (Mode/Discipline/Rounds/Start) |
| `!lo3` / `!live` | Start Live-On-3 countdown |
| `!cm` / `!cancelmatch` | Cancel live match, return to warmup |
| `!fe` / `!forceend` | Force end the match |
| `!nl` / `!cancelhalf` | Cancel current half |
| `!knife` | Start a knife round |
| `!readyall` | Force all players ready |
| `!unreadyall` | Force all players unready |
| `!warmix_status` | Show current menu settings |

---

## CVar Reference

### 5.1 Core / Match

| CVar | Default | Description |
|------|---------|-------------|
| `wm_active` | `1` | Enable/disable WarMod (0=off, 1=on) |
| `wm_bot_count` | `0` | Count bots in hostname player count |

### 5.7 Stats / Logging

| CVar | Default | Description |
|------|---------|-------------|
| `wm_stats_kills` | `1` | Track kills |
| `wm_stats_deaths` | `1` | Track deaths |
| `wm_stats_headshots` | `1` | Track headshots |
| `wm_stats_damage` | `0` | Track damage dealt |
| `wm_stats_assists` | `0` | Track assists |
| `wm_stats_clutch` | `0` | Track clutch wins |
| `wm_stats_mvp` | `0` | Track MVP |
| `wm_stats_economy` | `0` | Track economy stats |
| `wm_stats_score` | `1` | Track score |

### 5.8 Cleanup / Visual

| `wm_ct_score` | `0` | Counter-Terrorist score (hidden setter) |

---

## Cfg File Reference

### 6.1 on_server_start.cfg
Sets up aliases and SourceTV on server start.  
**Commands:** `wm_active`, `wm_hostname_info`

### 6.2 on_map_load.cfg
Executes on every map load. Sets up match ruleset.  
**Commands:** `wm_active`, `wm_max_rounds`, `wm_min_ready`, `wm_max_players`, `wm_match_config`, `wm_overtime`, `wm_overtime_max_rounds`, `wm_overtime_start_money`, `wm_auto_knife`, `wm_lock_teams`, `wm_auto_swap`, `wm_auto_record`, `wm_half_auto_ready`

### 6.3 ruleset_global.cfg
Global match ruleset applied during warmup.  
**Commands:** `wm_min_ready`, `wm_max_rounds`, `wm_match_config`, `wm_overtime`, `wm_overtime_max_rounds`, `wm_overtime_start_money`, `wm_auto_knife`, `wm_lock_teams`, `wm_auto_swap`, `wm_auto_record`, `wm_half_auto_ready`, `wm_half_auto_live`, `wm_auto_kick_team`, `wm_auto_kick_delay`, `wm_warmup_respawn`, `wm_damage`, `wm_bomb_frags`, `wm_defuse_frags`, `wm_remove_deathcam`, `wm_remove_deathcam_delay`, `wm_remove_help_hints`, `wm_remove_grenade_sound`, `wm_remove_ragdoll`, `wm_remove_ragdoll_delay`, `wm_block_nightvision`, `wm_block_warm_up_grenades`, `wm_modifiers`, `wm_show_info`, `wm_require_names`, `wm_auto_ready`, `wm_ingame_scores`, `wm_knife_hegrenade`, `wm_knife_flashbang`, `wm_knife_smokegrenade`, `mp_footsteps`, `mp_fraglimit`, `mp_maxrounds`, `mp_freezetime`, `mp_friendlyfire`, `mp_autoteambalance`, `mp_hostagepenalty`, `mp_roundtime`, `mp_forcerespawn`, `mp_falldamage`, `mp_flashlight`, `mp_limitteams`, `mp_timelimit`, `mp_c4timer`, `sv_alltalk`, `sv_pausable`, `sv_cheats`, `sv_voiceenable`, `sv_footsteps`, `sv_gravity`, `sv_friction`, `sv_accelerate`, `sv_airaccelerate`, `sv_stopspeed`, `sv_stepsize`, `sv_maxspeed`, `sv_specaccelerate`, `sv_specnoclip`, `sv_specspeed`

### 6.4 ruleset_mr6.cfg
6-round match ruleset (MR6).  
**Commands:** `wm_max_rounds`, `wm_min_ready`, `wm_max_players`, `wm_match_config`, `wm_overtime`

### 6.5 ruleset_mr9.cfg
9-round match ruleset (MR9).  
**Commands:** `wm_max_rounds`, `wm_min_ready`, `wm_max_players`, `wm_match_config`, `wm_overtime`

### 6.6 ruleset_mr12.cfg
12-round match ruleset (MR12).  
**Commands:** `wm_max_rounds`, `wm_min_ready`, `wm_max_players`, `wm_match_config`, `wm_overtime`

### 6.7 ruleset_mr15.cfg
15-round match ruleset (MR15).  
**Commands:** `wm_max_rounds`, `wm_min_ready`, `wm_max_players`, `wm_match_config`, `wm_overtime`

### 6.8 ruleset_warmup.cfg
**Commands:** `wm_color_tag`, `wm_color_name`, `wm_color_text`, `wm_color_admin`

---

## Manager Plugins

### Menu Plugin (warmod_manager_menu.sp)
**Version:** 1.2.6  
**Command:** `!warmix`  
Controls match setup:
- **Mode:** WarMod / Mix (label only, behavior identical)
- **Discipline:** 5v5 / 2v2 / 1v1
- **Rounds:** MR6 / MR9 / MR12 / MR15
- **Start Listen:** Launches warmup with ready-up

Settings persist in `configs/warmod_manager/menu_settings.cfg`.

### Hostname Plugin (warmod_manager_hostname.sp)
**Version:** 1.3.1  
**CVar:** `wm_hostname_info`  
Dynamic hostname shows:
- `[Waiting: N]` — N players needed to start
- `[Full]` — All players present
- `[T: X-Y:CT]` — Live match score (updates after first round)
- `[Match End]` — Match finished

### Leaver Plugin (warmod_manager_leaver.sp)
**Version:** 1.0.0  
Handles halftime character-pick enforcement:
- If a player doesn't pick a character within 30s, they're kicked
- Auto-live re-arms 10s after all players pick
- AFK warning at 20s via center text

### Damage Info Plugin (warmod_damage_info.sp)
Shows damage dealt/taken at round end and on death. Only during live rounds.

---

## Version History

### v1.5.0 (Current)
- Added `wm_bot_count` cvar for hostname player counting
- Added SourceTV exclusion from player count
- Added `Warmod_ApplyWarmupSettings()` native
- Added `Warmod_LaunchWarmup()` native
- Added `Warmod_CancelHalfAutoLive()` native
- Added `Warmod_ForceLive()` native
- Added halftime AFK/leaver plugin
- Fixed warmup settings application
- Fixed hostname score display timing
- Fixed ready panel auto-show behavior
- Fixed halftime auto-live timing
- Updated README documentation

### v1.4.2
- Fixed translation file corruption
- Fixed menu settings persistence

### v1.4.1
- Added `Warmod_LaunchWarmup()` native
- Fixed halftime ready panel

### v1.4.0
- Added `Warmod_OnWarmup()` forward
- Added `Warmod_SetReadySystem()` native
- Fixed halftime menu settings re-assertion
- Fixed warmup freezetime/bomb/respawn

### v1.3.3
- Initial release with menu, hostname, damage_info plugins

---

## Credits

- **Original:** GameTech (WarMod for CS:S)
- **Modified by:** Woobbie & Kam
- **Manager Plugins:** Woobbie

## License

This project is provided as-is for CS:S v34 community servers.
Warmup ruleset applied when entering warmup.  
**Commands:** `mp_roundtime`, `mp_buytime`, `mp_freezetime`, `mp_autokick`, `sv_alltalk`, `wm_max_rounds`, `wm_min_ready`, `wm_max_players`

### 6.9 on_match_lo3.cfg
Executes on Live-On-3. Handles the 3-2-1 countdown restarts.  
**Commands:** (uses `wait` aliases for restart timing)

### 6.10 on_match_ko3.cfg
Executes on knife round Live-On-3.  
**Commands:** (uses `wait` aliases for restart timing)

### 6.11 on_match_end.cfg
Executes when match ends. Shows end-info panel.  
**Commands:** (prints colored end-info lines)

### 6.12 warmod_colors.cfg
Color definitions for chat messages.  
**Commands:** `wm_color_tag`, `wm_color_name`, `wm_color_text`, `wm_color_admin`
| CVar | Default | Description |
|------|---------|-------------|
| `wm_remove_deathcam` | `1` | Remove deathcam |
| `wm_remove_deathcam_delay` | `1` | Seconds before removing deathcam |
| `wm_remove_help_hints` | `1` | Remove help hints |
| `wm_remove_grenade_sound` | `0` | Remove grenade sounds |
| `wm_remove_ragdoll` | `1` | Remove ragdolls |
| `wm_remove_ragdoll_delay` | `2` | Seconds before removing ragdolls |
| `wm_block_nightvision` | `1` | Block nightvision |
| `wm_block_warm_up_grenades` | `1` | Block grenades in warmup |

### 5.9 Chat / UI

| CVar | Default | Description |
|------|---------|-------------|
| `wm_prefix_text` | `[WarMod]` | Chat prefix |
| `wm_color_tag` | `{default}` | Color for tag |
| `wm_color_name` | `{green}` | Color for player name |
| `wm_color_text` | `{default}` | Color for message text |
| `wm_global_chat` | `0` | Enable global chat during match |
| `wm_ingame_scores` | `1` | Show ingame score panel |
| `wm_damage` | `0` | Show damage dealt messages |
| `wm_notify_version` | `1` | Notify players of WarMod version |

### 5.10 Warmup

| CVar | Default | Description |
|------|---------|-------------|
| `wm_warmup_respawn` | `1` | Respawn players in warmup (1=yes, 0=no) |
| `wm_join_respawn_wait` | `3` | Seconds to wait before respawning on join |

### 5.11 Internal / RCON

| CVar | Default | Description |
|------|---------|-------------|
| `wm_rcon_only` | `0` | Only allow RCON admins to use commands |
| `wm_live_override` | `0` | Override live match settings |
| `wm_modifiers` | `1` | Enable match modifiers |
| `wm_t_score` | `0` | Terrorist score (hidden setter) |
| `wm_ct_score` | `0` | Counter-Terrorist score (hidden setter) |
| `wm_match_config` | `0` | Match configuration (0=standard, 1=custom) |
| `wm_max_rounds` | `15` | Max rounds per half (MR15 default) |
| `wm_score_mode` | `0` | Score display mode |
| `wm_status` | `0` | Current match status (internal) |

### 5.2 Ready System

| CVar | Default | Description |
|------|---------|-------------|
| `wm_min_ready` | `10` | Minimum players needed to ready up |
| `wm_show_info` | `0` | Show ready panel automatically (1=yes, 0=only on !info) |
| `wm_auto_ready` | `0` | Auto-ready all players when min reached |
| `wm_require_names` | `0` | Require players to have a name to ready up |

### 5.3 Halftime / Swap

| CVar | Default | Description |
|------|---------|-------------|
| `wm_auto_swap` | `1` | Auto-swap teams at halftime |
| `wm_auto_swap_delay` | `3.0` | Seconds to wait before swapping |
| `wm_half_auto_ready` | `0` | Use ready system at halftime (1=yes) |
| `wm_half_auto_live` | `1` | Auto-start second half after swap delay (1=yes) |

### 5.4 Overtime

| CVar | Default | Description |
|------|---------|-------------|
| `wm_overtime` | `1` | Enable overtime on tie (1=yes) |
| `wm_overtime_max_rounds` | `3` | Overtime rounds (MR3) |
| `wm_overtime_start_money` | `10000` | Start money in overtime |

### 5.5 Knife Round

| CVar | Default | Description |
|------|---------|-------------|
| `wm_auto_knife` | `0` | Auto-start knife round before match |
| `wm_knife_hegrenade` | `0` | Allow HE grenades in knife round |
| `wm_knife_flashbang` | `0` | Allow flashbangs in knife round |
| `wm_knife_smokegrenade` | `0` | Allow smoke grenades in knife round |
| `wm_live_override_knife` | `0` | Override live settings during knife |

### 5.6 Teams / Players

| CVar | Default | Description |
|------|---------|-------------|
| `wm_max_players` | `10` | Max players in match (5v5=10, 2v2=4, 1v1=2) |
| `wm_lock_teams` | `1` | Lock teams during match |
| `wm_t` | `0` | Terrorist team score (internal) |
| `wm_ct` | `0` | Counter-Terrorist team score (internal) |
| `wm_auto_kick_team` | `0` | Auto-kick players who join wrong team |
| `wm_auto_kick_delay` | `10` | Seconds before auto-kicking |
| `wm_bot_count` | `0` | Count bots in hostname player count |
| `!warmix_status` | Show current menu settings |# WarMod — Woobbie & Kam x GameTech

**Version:** 1.3.2
**Platform:** Counter-Strike: Source **v34** dedicated server with **SourceMod 1.11.0**
**Description:** An automatic match ("warmod") system for CS:S v34 competitive servers — ready-up system, live-on-3, knife round, half-time team swap, overtime, SourceTV demo recording, score tracking and per-weapon statistics.

WarMod is built from **two SourcePawn plugins** plus a shared include:

| Plugin | File | Purpose |
|---|---|---|
| **warmod** | `warmod.sp` | The core match system (ready-up, LO3/KO3, score, overtime, admin commands, cvars) — also includes built-in score preservation across half-time team swaps |
| **warmod_damage_info** | `warmod_damage_info.sp` | Shows per-player damage dealt/taken in chat (round-end summary + on-death report) — only during **live match rounds (first half, second half and overtime)** |
| **warmod include** | `include/warmod.inc` | Shared constants, team/money helpers, stock functions and forwards |

---

## 1. How the WarMod System Works

WarMod is a **match manager**. It turns a normal CS:S server into a competitive match server by running this loop:

### The match flow (simple version)

1. **Server starts / map loads** → cfg files put the server in **warmup mode** (freezetime 0, endless round, $16000, alltalk on).
2. **Ready system** turns on (`wm_auto_ready`). A HUD shows **"Not enough players : N"** until enough people are on teams.
3. Players type **`!ready`** (or `!r`). When `wm_min_ready` players are ready → match starts.
4. **(Optional)** If `wm_auto_knife = 1`, a **knife round** happens first to decide who starts T/CT.
5. **Live on 3 (LO3)** — a 5-second countdown, the server loads the **match ruleset** (`wm_match_config`, e.g. MR15), restarts the round 3×, starts **SourceTV recording**, and opens a **match log**.
6. **First half** plays until one team hits `wm_max_rounds` (e.g. 15 in MR15).
7. **Half time** — teams **auto-swap** (`wm_auto_swap`), ready system turns back on, then **LO3 again** for the second half.
8. **Match end** — whoever has more rounds wins. If tied, **overtime** (`wm_overtime`: off / MRx / sudden death).
9. After the match: demo/log filenames get cleaned up, the **end-info panel** is shown (from `on_match_end.cfg`), and the server **returns to warmup**.

### What WarMod handles during all this

- **Ready-up system** — panels + chat commands so players confirm readiness.
- **Score tracking** — T/CT scores per half + overtime, printed at round end, synced to the scoreboard.
- **Knife round** — strip weapons to knife, winner picks side.
- **Team management** — locked teams mid-match (`wm_lock_teams`), max players, team swap at half time, team names (`wm_t`/`wm_ct`).
- **Demo & stats** — auto SourceTV demo + per-match log, optional MySQL result upload.
- **Cleanup mods** — ragdoll removal, deathcam switching, grenade/NVG blocking in warmup, help-hint removal.

### Match states (in the `wm_status` cvar)

| `wm_status` | What it means |
|---|---|
| 0–4 | Warmup / no match (ready system off/on, knife pending/active) |
| 5 / 8 | **Match live** — first half / second half |
| 6 / 7 | Half-time — ready system off / ready-up for round 2 |
| 9 / 10 | Overtime half-time — ready system off / ready-up |
| 11, 12 (+ overtime# × 2) | **Overtime live** — first / second half |

---

## 2. Requirements & Setup

- **CSS v34 dedicated server** (game folder `cstrike`)
- **SourceMod 1.11.0** installed
- **ClientMod extension** (`clientmod` + `clientmod/multicolors`) — required for colored chat output (`WM_CPrintToChat` etc.). Without it the plugin will fail to load.
- `adminmenu` (ships with SourceMod) — enables the WarMod entry in the in-game admin menu.
- **Optional:** a MySQL database if you enable `wm_upload_results`.

**Install:**
1. Copy `addons/` and `cfg/` into your server root (merge with existing `addons/sourcemod/` and `cfg/`).
2. Compile the two `.sp` scripts (SourceMod `compiler/spcomp` or `scripting/compile.exe`) and place the `.smx` files in `addons/sourcemod/plugins/`.
3. Grant the WarMod admin flag to your admins (see section 5).
4. Put `exec warmod/on_server_start.cfg` in your `autoexec.cfg` (or use the supplied `cfg/autoexec.cfg`) and `exec warmod/on_map_load.cfg` in `server.cfg`.
5. Restart / change map. Type `wm_version` to confirm it loaded.
---

## 4. Commands

WarMod registers its commands as **console commands**, but they also work in **chat** with the `!` / `/` / `.` prefix, and with the `sm_` prefix.  
Example: admin command `forcestart` → usable as `forcestart`, `sm_forcestart`, `!forcestart`, `/forcestart`.

> **Admin flag note** — almost every admin command uses the **`ADMFLAG_CUSTOM1`** flag. In SourceMod 1.11 custom flag 1 is granted with the flag letter **`p`**. So in `admins.cfg` add `"p"` to the entry's flags, or add `"p"` to the `flags` array in `groups.cfg`. (`p`/`q`/`r`/`s`/`t` = custom flags 1–5; `z` = root.) The password command uses `l` (passwd).

### 4.1 Player commands (everyone)

| In chat | Aliases | Console command | Effect |
|---|---|---|---|
| `!ready` | `!rdy`, `!r` | `ready` | Mark yourself **ready** (must be on T/CT). |
| `!unready` | `!notready`, `!unrdy`, `!notrdy`, `!ur`, `!nr` | `unready` | Mark yourself **not ready**. |
| `!scores` | `!score`, `!s` | `scores` | Show the **match score** (T/CT + overtime if live). |
| `!info` | `!i` | `info` | Show the **ready-up panel** privately (if enabled). |
| `!help` | — | (stub) | Intended help command (currently no-op in code). |
| `!wm_readylist` | `!wmrl` | `wm_readylist`, `wmrl` | List every **ready / unready** player in console. |
| `!wm_cash` | — | `wm_cash` | Show your **team's money** (sorted, with weapon indicator), if `wm_round_money = 1`. |
| `!wm_version` | — | `wm_version` | Print plugin **name/version/description**. |
| `@message` | — | — | **Global admin chat** — sends the message to all players in green text. Requires the `adm` (chat) admin flag and `wm_global_chat = 1`. |
| `buy` / `jointeam` / `spectate` | — | (blocked) | Intercepted by WarMod: NVGs/grenades blocked in warmup/knife, team locked mid-match. |

### 4.2 Admin commands (`ADMFLAG_CUSTOM1` = custom flag `p`, unless noted)

| In chat | Aliases | Console | Effect |
|---|---|---|---|
| `!readyup` | `!ru` | `readyup`, `ru` | Toggle the **ReadyUp system** on/off. |
| `!readyon` | `!ron` | `readyon`, `ron` | Turn ReadyUp **on** (+ everyone unready). |
| `!readyoff` | `!roff` | `readyoff`, `roff` | Turn ReadyUp **off**. |
| `!forceallready` | `!far` | `forceallready`, `far` | Force every team player **ready** (can trigger LO3). |
| `!forceallunready` | `!faur` | `forceallunready`, `faur` | Force every team player **unready**. |
| `!lo3` | `!forcestart`, `!fs` | `lo3`, `forcestart`, `fs` | **Force Live-On-3** now (skip ready count, 5s countdown). |
| `!forceend` | `!fe` | `forceend`, `fe` | **Force end** the current match (back to warmup). |
| `!knife` | `!ko3` | `knife`, `ko3` | Start a **Knife-On-3** round (strip weapons → knife + exec knife config). |
| `!cancelknife` | `!ck` | `cancelknife`, `ck` | **Cancel the knife round** and restart the round. |
| `!notlive` | `!nl`, `!cancelhalf`, `!ch` | `notlive`, `nl`, `cancelhalf`, `ch` | Declare the **current half not live** (reset half + restart round). |
| `!cancelmatch` | `!cm` | `cancelmatch`, `cm` | **Cancel the whole match** (reset all scores → warmup). |
| `!swap` | — | `swap` | **Swap all players** to the opposite team (manual half swap). |
| `!t` / `!ct` | — | `t` / `ct` | Set the **Terrorist / CT team name** (used in score + demo/log filenames). |
| `!minready` | — | `minready` | Set or show `wm_min_ready`. |
| `!maxrounds` | — | `maxrounds` | Set or show `wm_max_rounds`. |
| `!active` | — | `active` | Toggle the `wm_active` master switch. |
| `!pwd` / `!pw` | — | `pwd`, `pw` | **`ADMFLAG_PASSWORD` (`l`)** — set or show `sv_password`. |

> With `wm_rcon_only = 1`, all the above are restricted to **RCON / server console** and return "WarMod Rcon Only" from in-game.

**Admin menu** — with `adminmenu` loaded, admins with custom-1 get a **"WarMod Commands"** category containing: Force Start, ReadyUp, Knife, Cancel Half, Cancel Match, Force All Ready/Unready, Toggle Active.
### 4.3 Console / server commands & aliases

- `wm_version` — print plugin version/description.
- `wm_readylist` / `wmrl` — list ready/unready players.
- `wm_cash`, `score` — same as the player commands above.
- From `warmod/on_server_start.cfg`:
  - `mr15` → `wm_match_config warmod/ruleset_mr15.cfg`
  - `mr9` → `wm_match_config warmod/ruleset_mr9.cfg`
  - `lo3` → `forcestart`
  - `r` → `mp_restartgame 1`
  - Map shortcuts: `d2`/`dust2` (de_dust2), `nuke`, `train`, `ferno`/`inferno`, `cbble`, `prodigy`, `temple` (de_losttemple_pro), `season`, `contra`, `tuscan`, `russka`, `mill`/`cplmill` (de_cpl_mill)

### 4.4 Command reference summary (from the source)

| Registered command | Handler | Flags | Alias(es) | Purpose |
|---|---|---|---|---|
| `score` | `ConsoleScore` | none | — | Show match score (console/chat) |
| `wm_version` | `WMVersion` | none | — | Show version |
| `say` / `say_team` | `SayChat` / `SayTeamChat` | none | — | Chat intercept: ready/scores/info/@-global-chat |
| `buy` | `RestrictBuy` | none | — | Block NVG/grenades in warmup/knife |
| `jointeam` / `spectate` | `ChooseTeam` | none | — | Lock teams / max-players mid-match |
| `wm_readylist` / `wmrl` | `ReadyList` | none | — | List readies |
| `wm_cash` | `AskTeamMoney` | none | — | Show team money |
| `notlive` / `nl` / `cancelhalf` / `ch` | `NotLive` | custom1 | 4 | Reset current half |
| `cancelmatch` / `cm` | `CancelMatch` | custom1 | 2 | Reset match |
| `readyup` / `ru` | `ReadyToggle` | custom1 | 2 | Toggle ready system |
| `t` / `ct` | `ChangeT` / `ChangeCT` | custom1 | 1 | Set team names |
| `swap` | `SwapAll` | custom1 | 1 | Swap all players |
| `pwd` / `pw` | `ChangePassword` | password | 2 | Set sv_password |
| `active` | `ActiveToggle` | custom1 | 1 | Toggle wm_active |
| `minready` | `ChangeMinReady` | custom1 | 1 | Set wm_min_ready |
| `maxrounds` | `ChangeMaxRounds` | custom1 | 1 | Set wm_max_rounds |
| `knife` / `ko3` | `KnifeOn3` | custom1 | 2 | Start knife round |
| `cancelknife` / `ck` | `CancelKnife` | custom1 | 2 | Cancel knife |
| `forceallready` / `far` | `ForceAllReady` | custom1 | 2 | Force all ready |
| `forceallunready` / `faur` | `ForceAllUnready` | custom1 | 2 | Force all unready |
| `lo3` / `forcestart` / `fs` | `ForceStart` | custom1 | 3 | Force live on 3 |
| `forceend` / `fe` | `ForceEnd` | custom1 | 2 | Force end match |
| `readyon` / `ron` | `ReadyOn` | custom1 | 2 | Ready system on |
| `readyoff` / `roff` | `ReadyOff` | custom1 | 2 | Ready system off |
| `wm_reload_damage_colors` | (damage_info plugin) | none | — | Reload damage colors config |

> **Chat prefixes:** `!` `/` `.` all work, e.g. `!r`, `/ready`, `.scores`. In `say_team` the same commands also work.

---
