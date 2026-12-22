# WarMod & WarMod Manager `v2.2.0`

> Competitive match plugin for Counter-Strike: Source v34.

| Requirement | Version |
| :--- | :--- |
| SourceMod | `1.11+` |
| ClientMod API | required (`clientmod` + `multicolors` includes for chat colors) |
| Game | `CS:S V34 Vanilla`   `CS:S ClientMod` |

Copy the `Warmod` folder content into `cstrike/`.

---

## Files

```text
    |-- addons/sourcemod/
    |   |-- configs/
    |   |   |-- warmod_damage_colors.cfg
    |   |   |-- warmod_live_override.txt
    |   |   |-- warmod_live_override_knife.txt
    |   |   |-- warmod_manager/
    |   |   |   |-- menu_settings.cfg
    |   |   |   |-- Cpositions.txt
    |   |   |   |-- advert_match.txt
    |   |   |   |-- advert_warmup.txt
    |   |   |   |
    |   |-- scripting/
    |   |   |-- warmod.sp
    |   |   |-- warmod_manager_helper.sp
    |   |   |-- warmod_manager_menu.sp 
    |   |   |-- warmod_manager_hostname.sp 
    |   |   |-- warmod_manager_liveguard.sp 
    |   |   |-- warmod_damage_info.sp 
    |   |   |-- warmod_manager_captain.sp 
    |   |   |-- warmod_manager_ask.sp 
    |   |   |-- warmod_manager_endmapvote.sp
    |   |   |---warmod_manager_votestop.sp
    |   |   |---warmod_manager_advert.sp
    |   |   |-- include/warmod.inc
    |   |   | 
    |   |-- translations/
    |       |-- warmod.phrases.txt
    |       |-- warmod_manager/hostname.txt
    |       |-- warmod_manager/liveguard.txt
    |       |-- warmod_manager/helper.txt
    |       |-- warmod_manager/menus.txt
    |       |-- warmod_manager/captain.txt
    |       |-- warmod_manager/ask.txt
    |-- cfg/
        |-- autoexec.cfg
        |-- server.cfg
        |-- warmod/
            |-- on_server_start.cfg
            |-- server_info.cfg
            |-- on_map_load.cfg
            |-- on_match_lo3.cfg
            |-- on_match_ko3.cfg
            |-- on_match_end.cfg
            |-- ruleset_warmup.cfg
            |-- ruleset_mr15.cfg
            |-- ruleset_mr12.cfg
            |-- ruleset_mr9.cfg
            |-- ruleset_mr6.cfg
            |-- ruleset_global.cfg
```

## Players

Chat with `!` (or `/` or `.`). Team chat variants work too.

| Chat | Action |
| :--- | :--- |
| `!ready` / `!rdy` / `!r` | Mark yourself ready |
| `!unready` / `!notready` / `!unrdy` / `!notrdy` / `!ur` / `!nr` | Mark yourself not ready |
| `!scores` / `!score` / `!s` | Show match score |
| `!info` / `!i` | Show ready panel (private, needs `wm_show_info 1`) |
| `!ask` / `!replace` | repalce with player on spec |
| `!clan` / `!c` | Change team tag by captain during live match |

Console commands (any player):

| Command | Action |
| :--- | :--- |
| `score` | Print score (console) |
| `wm_version` | Print version (console) |
| `wm_cash` | Show teammates money |
| `wm_readylist` / `wmrl` | List ready players |

---

## Admins

Chat with `!` (or `/`), console with `sm_`. Needs `CUSTOM1` flag unless noted.

| Command | Action |
| :--- | :--- |
| `!lo3` / `!forcestart` / `!fs` | Start match now (bypasses ready count) |
| `!knife` / `!ko3` | Start knife round |
| `!cancelknife` / `!ck` | Cancel knife round |
| `!notlive` / `!nl` / `!cancelhalf` / `!ch` | Half not live, restart round |
| `!cancelmatch` / `!cm` | Cancel match, back to warmup |
| `!forceend` / `!fe` | End match now |
| `!readyon` / `!ron` | Ready system on (blocked during knife round) |
| `!readyoff` / `!roff` | Ready system off |
| `!readyup` / `!ru` | Toggle ready system (blocked during knife round) |
| `!forceallready` / `!far` | All players ready |
| `!forceallunready` / `!faur` | All players not ready |
| `!cpos` | Change captains fight positions |
| `!t <name>` | Set T team name |
| `!ct <name>` | Set CT team name |
| `!swap` | Swap all players (manual, no score save) |
| `!minready <n>` | Ready players needed (`wm_min_ready`) |
| `!maxrounds <n>` | Rounds before swap (`wm_max_rounds`) |
| `!active` | Toggle WarMod on/off (`wm_active`) |
| `!pwd` / `!pw` | Set or show password (`PASSWORD` flag) |
| `!wm_bot_ready` | Force bots ready |
| `!wm_bot_respawn` | Respawn dead bots (skips class-less) |
| `wm_auto_half_live` / `wmahl` | Arm halftime auto-LO3 (only when `wm_ready_system 0/1`; `now` skips the 10 s minimum) |
| `!warmix` / `!wm` | Setup menu |
| `sm_warmix_mode 0/1` | Mode: `0` WarMod, `1` Mix |
| `sm_warmix_disc 0/1/2` | `0` 5v5, `1` 2v2, `2` 1v1 |
| `sm_warmix_rounds 0-3` | `0` MR15, `1` MR12, `2` MR9, `3` MR6 |
| `sm_warmix_loadcfg` | Reload menu settings |
| `sm_warmix_save` | Save menu settings |
| `sm_warmix_status` | Show menu settings |

---

## Settings

### Match

| CVar | Default | Action |
| :--- | :--- | :--- |
| `wm_require_names` | `0` | Need `!t` / `!ct` before LO3 |
| `wm_score_mode` | `1` | `1` best of, `2` first to |
| `wm_play_out` | `0` | Finish all rounds anyway |
| `wm_overtime` | `1` | `0` off, `1` MR, `2` sudden death |
| `wm_overtime_max_rounds` | `3` | Overtime rounds |
| `wm_overtime_start_money` | `10000` | Overtime money |
| `wm_match_config` | `warmod/ruleset_mr15.cfg` | Match config file |
| `wm_endmatch_ms_delay` | `3.0` | Seconds to wait after match end before resetting |


### Halftime / Ready

| CVar | Default | Action |
| :--- | :--- | :--- |
| `wm_ready_system` | `2` | `0` off, `1` warmup only, `2` warmup + halftimes wait for `.ready` |
| `wm_half_auto_live` | `1` / `0` (`ruleset_global.cfg`) | Auto-LO3 after swap once all players respawned (modes `0`/`1` only) |
| `wm_auto_swap` | `1` | Swap at halftime |
| `wm_liveguard_enable` | `1` | Halftime AFK kick |
| `wm_liveguard_time` | `20` | Seconds before kick |
| `wm_liveguard_ban_time` | `0` | `0` kick only, else ban minutes |
| `wm_captain_half_ready` | `0` | `1` Show ready panel on (half time + overtime) |
| `wm_liveguard_show_counter` | `0` | `1` Show live guard kick counter |

### Knife

| CVar | Default | Action |
| :--- | :--- | :--- |
| `wm_auto_knife` | `0` | Knife before live |
| `wm_knife_hegrenade` | `0` | HE on knife round |
| `wm_knife_flashbang` | `0` | Flashbangs on knife round (`0`-`2`) |
| `wm_knife_smokegrenade` | `0` | Smoke on knife round |

### Ready display

| CVar | Default | Action |
| :--- | :--- | :--- |
| `wm_show_info` | `1` | Allow `!info` panel |

### Record

| CVar | Default | Action |
| :--- | :--- | :--- |
| `wm_auto_record` | `1` | Record SourceTV demo |
| `wm_save_dir` | `demos` | Demo and log folder |
| `wm_prefix_logs` | `1` | `_` prefix unfinished demos |

### Misc

| CVar | Default | Action |
| :--- | :--- | :--- |
| `wm_active` | `1` | Master switch |
| `wm_rcon_only` | `0` | Admin cmds RCON only |
| `wm_global_chat` | `1` | `@` global chat |
| `wm_team_target` | `1` | Helper team-lock authority (full match lock, class menu on re-select) |
| `wm_helper_enable` | `1` | Helper plugin master switch |
| `wm_round_money` | `1` | Show teammates money |
| `wm_ingame_scores` | `1` | Scores at round end |
| `wm_damage` | `1` | `0` removed, `1` on death, `2` delayed to round end |
| `wm_warmup_respawn` | `1` | Respawn in warmup |
| `wm_auto_kick_team` | `0` | Kick losing team |
| `wm_auto_kick_delay` | `10` | Kick wait seconds |
| `wm_bot_count` | `0` | Count bots as ready (`1` in shipped `ruleset_global.cfg`) |
| `wm_block_nightvision` | `1` | Block nightvision |
| `wm_block_warm_up_grenades` | `0` | Block warmup nades |
| `wm_bomb_frags` | `0` | 3 pts for plant boom |
| `wm_defuse_frags` | `0` | 3 pts for defuse |
| `wm_remove_help_hints` | `1` | Remove help hints |
| `wm_remove_grenade_sound` | `0` | Remove fire in hole sound |
| `wm_remove_ragdoll` | `1` | Remove bodies |
| `wm_remove_ragdoll_delay` | `2` | Body remove delay |
| `wm_remove_deathcam` | `1` | Switch view on death |
| `wm_remove_deathcam_delay` | `1.4` | View switch delay |
| `wm_modifiers` | `1` | Green RCON, short team say |
| `wm_hostname_info` | `1` | Dynamic hostname |
| `wm_cvar_hide` | `1` | Hide `server_cvar` chat notifications (engine-level Pre-hook) |
| `wm_live_override` | `1` | Internal LO3 execution instead of `wm_live_config` (wait fix) |
| `wm_live_override_knife` | `1` | Same for knife (`wm_knife_config`) |
| `wm_captains_enable` | `1` | Enable or Disable 0 Captains |
| `wm_captains_auto_select_time` | `30` | Time for Auto select Captains |
| `wm_replace_allow_ask` | `1` | Allow to replace Spectator |
| `wm_endmatch_votemap` | `1` | vote for the next map at the end of a match |
| `wm_endmatch_vote_time` | `30` | End Vote Timer |
| `wm_endmatch_exclude_recent` | `4` | Recently played maps to exclude from the end-match vote |
| `wm_advert_enable` | `1` | Enable warmup/live advertisements |
| `wm_advert_interval` | `120` | Seconds between advertisements |
| `wm_autoreset_enable` | `1` | Enable map reset when the server is empty |
| `wm_autoreset_map` | `aim_ak` | Map to switch to when the server is empty |
| `wm_autoreset_delay` | `60` | Empty-server delay before changing maps |
| `wm_autoreset_ignore_bots` | `1` | Ignore bots and SourceTV when checking if the server is empty |
| `wm_autoreset_cancel_match` | `1` | Cancel an active match before auto-resetting |
| `wm_spawn_protection` | `3` | Warmup Spawn Protection Seconds and 0 Disable| 
| `wm_round_end_delay`  | `3` | Time between round end & next round start |


### Files & Internal

| CVar | Default | Action |
| :--- | :--- | :--- |
| `wm_live_config` | `warmod/on_match_lo3.cfg` | LO3 config file |
| `wm_knife_config` | `warmod/on_match_ko3.cfg` | KO3 config file |
| `wm_reset_config` | `warmod/on_match_end.cfg` | End config file |
| `wm_status` | `0` | Match status (auto) |
| `wm_t_score` | `0` | T score (auto) |
| `wm_ct_score` | `0` | CT score (auto) |
| `wm_t` | `Terrorists` | Starting T name (auto) |
| `wm_ct` | `Counter-Terrorists` | Starting CT name (auto) |
| `wm_stats_enabled` | `1` | Stats logging (`0` in shipped `on_map_load.cfg`) |
| `wm_stats_method` | `2` | `0` udp, `1` file, `2` both |
| `wm_stats_trace` | `0` | Log player positions |
| `wm_stats_trace_delay` | `5` | Position log delay |

---
