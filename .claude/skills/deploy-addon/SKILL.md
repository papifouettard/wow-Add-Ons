---
name: deploy-addon
description: Install an addon of this repository into the user's WoW Forever client so they can test it in game. Use after changing an addon when the user wants to test it, or when they ask to push, deploy or install an addon in the game.
argument-hint: "[addon folder name, e.g. TimbermawTracker]"
---

# Deploy an addon to the WoW Forever client

Copies the addon folder as it is on disk (the checked-out branch, uncommitted changes included)
into the game's AddOns folder. The assistant runs it with the Bash tool, plain shell commands:
PowerShell scripts with `-ExecutionPolicy Bypass` were refused by the permission checks.

The game's AddOns folder is
`/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns`, writable by the user
without administrator rights.

Write every path in full, with the addon name typed in (`<Name>` below). Never build an `rm`
target from shell variables: Claude Code's safety check refuses it.

## Steps

1. Pick the addon: the argument if given, otherwise the addon changed in this conversation. If
   that is unclear, ask. It must be a folder of the repository holding `<Name>.toc`.
2. Check that the installed folder is not a junction or link to the repository (the game would
   already read the repository, and deleting it would delete the source):
   ```bash
   powershell.exe -NoProfile -Command "(Get-Item -LiteralPath 'C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\<Name>' -ErrorAction SilentlyContinue).LinkType"
   ```
   Any output (`Junction`, `SymbolicLink`) → stop: nothing to copy, the user only needs `/reload`.
3. Note whether the `.toc` differs from the installed one, before replacing it:
   ```bash
   cmp -s "/c/Users/Pépé/OneDrive/Documents/WowAddons/<Name>/<Name>.toc" "/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/<Name>/<Name>.toc" && echo "toc unchanged" || echo "toc changed or new"
   ```
4. Replace the installed folder with the repository's, without the assistant notes, and check
   the copy (it ends with "copy identical"):
   ```bash
   rm -rf "/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/<Name>" && cp -r "/c/Users/Pépé/OneDrive/Documents/WowAddons/<Name>" "/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/" && rm -f "/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/<Name>/CLAUDE.md" && diff -rq --exclude=CLAUDE.md "/c/Users/Pépé/OneDrive/Documents/WowAddons/<Name>" "/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/<Name>" && echo "copy identical"
   ```
   `Dev.lua` is copied on purpose: this is the development machine, so dev commands are on.
   Never touch the game's `WTF` folder: saved variables live there and must survive.
   Never touch other folders in AddOns (other addons, the user's `*.old` backups).
5. Tell the user, in French, what to do in game:
   - `.toc` unchanged: `/reload` (the game can stay open during the copy).
   - `.toc` changed, new addon or file added: quit and restart the game, since the client reads
     the `.toc` and the file list only at startup.
   - Suggest `/console scriptErrors 1` to see Lua errors, and say what to check for the change
     being tested.
