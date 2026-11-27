# Timbermaw Tracker

A small window that tells you how far you are from Exalted with **Timbermaw Hold**, for
World of Warcraft: Forever.

## What it shows

- Your current standing and progress in it, with a dial on top of the window.
- The Deadwood Headdress Feathers and Winterfall Spirit Beads you hold (bags and bank), how many
  turn-ins they make and the standing you reach by handing them in.
- How many Deadwood / Winterfall furbolgs you still have to kill before kills stop giving
  reputation.
- How many Deadwood / Winterfall furbolgs this character has killed since the addon was
  installed, kills after the reputation cap included. A furbolg counts when it dies while it is
  your target, your focus or shows a nameplate, and you or your group get credit for it: show
  enemy nameplates (V key by default) so no kill is missed. The total is kept in your `WTF`
  folder, so updating or reinstalling the addon does not reset it.
- How many feathers or beads you still need for Exalted.

The window shimmers on every Timbermaw gain, and the kills line blinks when it goes down. It gets
more ornate as you climb: a green border at Friendly, laurels at Honored, the silver rare dragon at
Revered and the gold elite dragon at Exalted.

## Commands

| Command | Effect |
|---|---|
| `/grume` or `/timbermaw` | Show or hide the window (drag it to move it) |
| `/grume cap honored` or `/grume cap revered` | Standing at which furbolg kills stop giving reputation (default: Revered) |
| `/grume diplo 0-5` | Your Diplomat legacy perk rank (+2% reputation per rank) |
| `/grume reset` | Move the window back to the center of the screen |

## Values used

- Normal furbolg kill: 5 reputation. Named and rare furbolgs are not counted.
- 5 feathers or 5 beads: 50 reputation.
- Kills are counted until Revered by default. Some sources say they stop at Honored on WoW
  Forever: if you no longer gain reputation from kills at Honored, use `/grume cap honored`.
- Severed Legashi Horns and Blackmaw Pouches are not tracked yet.

## Installation

Copy the `TimbermawTracker` folder into `World of Warcraft\_forever_\Interface\AddOns\`.
