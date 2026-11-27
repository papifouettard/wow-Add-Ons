# WoW addons

Each subfolder is one World of Warcraft addon (folder name = addon name = .toc name).
The user speaks French: answer in French, but write code, comments and in-game texts in English.

## Target client
- Game: "WoW forever", client version 1.60.1.71139. Modern engine (build 71139), so the
  modern Classic Lua API applies, not the old 1.12 one.
- `## Interface: 16001` is derived from the version number and not confirmed in game.
  Check with `/dump select(4, GetBuildInfo())`.

## API facts already established
- Combat log: `COMBAT_LOG_EVENT_UNFILTERED` + `CombatLogGetCurrentEventInfo()`.
- "WoW forever" 1.60.1 is listed by warcraft.wiki.gg as its own client line, built on the
  12.0 ("Midnight") API generation, with its addon restrictions.
- EMOTES CANNOT BE PLAYED BY ADDON CODE on this client: calling the emote API from event
  handlers raised ADDON_ACTION_FORBIDDEN in game (AutoReact 0.3.0). The wiki marks
  `C_ChatInfo.PerformEmote(emoteName [, targetName])` "AllowedWhenUntainted" (added in forever
  1.60.1); `DoEmote` is deprecated/removed. Only a hardware event going through secure code
  (e.g. a SecureActionButtonTemplate macro button the player presses) can play an emote, and
  secure attributes cannot be changed in combat.
- Patch 12.0 notes say registering COMBAT_LOG_EVENT_UNFILTERED errors on 12.0 clients; whether
  that applies to forever 1.60.1 is unverified.
- `TargetUnit`, `TargetLastTarget` and other targeting functions are protected: an addon cannot
  change the player's target. Never design a feature that needs it.
- `CHAT_MSG_TEXT_EMOTE` payload: text, playerName, ..., guid is the 12th argument.

## Working constraints
- No Lua interpreter on this machine: code cannot be run or syntax-checked here, only in game.
  Say so when reporting changes.
- Install: copy the addon folder into `World of Warcraft\<client folder>\Interface\AddOns\`.
