# AutoReact

Plays emotes automatically in reaction to what happens around the player.
When the user asks for "a new reaction" or a new idea without naming an addon, it is a new rule here.

## Structure (AutoReact.lua)
- A rule is registered with `RegisterRule{ key, description, defaults, cooldownGroup?, onCombatLog?, events? }`.
  Handlers receive `(rule, cfg, ...)`; `cfg` is `AutoReactDB.rules[key]`.
- `React(rule, cfg, personKey, personName, canWait)` applies the per-person cooldown
  (shared between rules of the same `cooldownGroup`) and plays `cfg.emote`.
- Anti-spam is per rule: each rule's `cooldown` option counts per person. The user does not
  want a global anti-spam: `globalCooldown` (all rules together) stays available but is 0 (off)
  by default. When it is on, `Emote()` drops the emote, or queues it when `canWait` is true.
- Saved variables: `AutoReactDB`. Options missing from the defaults are pruned at load.
- Slash commands `/autoreact` and `/areact` are generic: `set <rule> <option> <value>` works for
  any option of any rule, so a new rule needs no new command.

## Rules
| key | trigger | emote |
|---|---|---|
| spit | opposite-faction player attacks you | SPIT |
| heal | another player heals you | WAVE |
| buff | another player buffs you | THANK |
| kill | you or your pet kill an opposite-faction player | CHEER |
| targeted | same-faction player not in your group targets you | IDIOT |
| laugh | someone nearby does /idiot (text match "idiot") | LAUGH (/mdr) |
| death | a group member dies (pets optional) | CRY |
| levelup | a player near you levels up | CONGRATULATE (/félicitations) |
| allykill | a friendly player lands a killing blow near you | CHEER (/acclame) |
| lowhealth | your health drops below 20% — priority, no cooldown, said twice | HELPME (/aidemoi) |
| interrupt | you or your pet interrupt an enemy's spell | CHICKEN (/ailes) |
| blind | a rogue blinds you (takes precedence over spit) | YAWN (/bâille) |
| loot | someone else wins a loot roll in a dungeon or raid | DROOL (/baver) |

- `EmoteNow()` plays an emote immediately, bypassing every cooldown (used by `lowhealth` only).
- Emotes are aimed by name only at players; at creatures they are untargeted.

## Known limits, to verify in game
- `targeted` and `levelup` only see players with a unit token: target, mouseover, nameplates, group.
- `laugh` matches the localized emote text; the French text of /idiot is unverified.
- Emote tokens are assumed from the English commands, not checked in the French client:
  LAUGH (/mdr), IDIOT, CONGRATULATE, CHICKEN (/ailes, least certain), HELPME, YAWN, DROOL.
- `loot` parses CHAT_MSG_LOOT with the LOOT_ROLL_WON* global format strings.
