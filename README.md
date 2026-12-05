# WoWSims Gear Sync

The in-game companion to [wowsims.com](https://www.wowsims.com/forever/) for WoW Forever. Get it on [CurseForge](https://www.curseforge.com/wow/addons/wowsims-gear-sync).

Work out your gear on the site, use Export > JSON there, paste it into Gear Sync, and it shows you which pieces you're wearing, which are in your bags or bank, and which you don't have yet. Equip what you have, save it as a set, or see what you still need. It reads the rest of the plan too: talents, professions, consumables and the buffs the sim assumed. And you can share your sets and talent builds with other Gear Sync players and look through theirs.

Finding upgrades stays on the site. No stat weights, gear scores or upgrade picks, ever: Gear Sync only shows what the sim gave you.

In English, German, French, Spanish and Chinese (simplified and traditional).

![Gear Sets](docs/screenshots/01-gear-sets.png)

## What it does

- **Gear Sets**: save what you're wearing, equip a set again or unequip it (out of combat), edit, delete, link it in chat. Each set shows on a paper doll with where every piece is. Sets also go in the game's Equipment Manager, so you can put one on an action bar. With no set picked it points out missing enchants and empty sockets on what you wear. Each set also remembers your professions. Tier 0.5 pieces count for the tier 0 pieces they were upgraded from. Set and build names take letters, numbers, apostrophes and spaces.
- **Sim DPS**: add the DPS the sim gave you and pick the fight from the sim's list (Raid Target, Movement, Dynamic Adds, Custom Boss, or your own). It shows with the set, and if your number looks way off next to others with the same gear, Gear Sync says so.
- **Import**: paste the site's JSON, the sim's saved gear sets or talent builds (text starting with `wowsims-saved`), or the WowSims Exporter's text. Equip what you have, save it as a set.
- **Batch results**: paste the sim's Batch results CSV and see its ranking in game, each result on the paper doll with how many pieces you have.
- **Gear Finder**: gear sets and talent builds other Gear Sync players share, plus yours ("Show mine"). Sets show as paper dolls, cards or a list; builds as cards or a list. Search, sort, show only sets with a DPS, and see each one against yourself: which pieces you already have, how far your talents are from the build. Save one as yours, see what you'd still need, learn the talents, leave a comment. Comments travel with the set and the owner can clean them up.
- **Plan**: the plan's class, talents compared with yours, professions, consumables with how many you have (and Take from bank), and the buffs the sim assumed.
- **Talents**: a build's trees like the talent window, compared with yours. Learn these talents only spends unspent points; it never resets anything.
- **Still need**: items you don't have yet, enchants or gems the plan has that yours don't, and the plan's consumables. Shift-click to link (with your chat box open), or copy the list.
- **At the Auction House**: a shopping list beside the AH with the missing pieces of a set you can buy, plus its plan's consumables. Click one to search for it.
- **Inspect**: inspect your target to see their gear and talents; the last twenty are kept.
- **Export**: with the WowSims Exporter installed, opens its window with you wearing a set (nothing gets equipped), ready to paste into the site. Gear Sync itself never exports anything.
- **Setup and tour**: a short setup the first time you open it, and a tour of every tab.
- **Settings**: the look (Classic, Dark, Darker classic or Modern), character window and minimap buttons, chat messages, bank memory, the gear check, the Equipment Manager, tabards, the AH shopping list, links and commands.

| | |
|---|---|
| ![Import](docs/screenshots/02-import.png) | ![Gear Finder](docs/screenshots/03-gear-finder.png) |
| ![Builds](docs/screenshots/04-builds.png) | ![Plan](docs/screenshots/06-plan.png) |
| ![Inspect](docs/screenshots/05-inspect.png) | ![Settings](docs/screenshots/08-settings.png) |
| ![Setup](docs/screenshots/09-setup.png) | ![Tour](docs/screenshots/10-tour.png) |

## Sharing

- **Sharing is on from the start**, to everyone on your faction. Change who gets your sets in the Gear Finder tab, My sharing: everyone, guild and party, guild only, party only, or nobody.
- **Battle.net friends** on any realm or faction get your sets too, and you get theirs (setting "Battle.net friends too").
- **Only your class**: the Gear Finder shows each player the sets and builds for their own class, so yours show to players of your class. A chat link works for anyone.
- **The 3D model is always you**: the game only lets addons show your own character, so a shared set is shown on you.
- Shared sets go out through hidden addon messages, never chat. Untick "Share this one" (or click it under My sharing) to keep a set to yourself. "Send my shares now" sends everything again if someone's missing yours.
- One chat note when someone has a newer Gear Sync; `/wsgs version` lists who has which.

## Usage stats

Off unless you say yes (the setup asks once, or Settings > Share anonymous usage stats). It counts which tabs, buttons, commands and settings get used, so I know what to work on.

- **Recorded:** tabs and windows opened, slash command words, what you do (save, equip, import...), which part hit an error (never the message), settings you changed, and your class, faction, game language and Gear Sync version, whether the WowSims Exporter is loaded, rough counts of sets and builds, common bag addons loaded.
- **Never recorded:** names (yours, your sets', anyone's), realm, guild, descriptions, comments, items, gold, where you are, who you share with.
- It goes out under a random ID that isn't tied to any character. Settings > What's recorded shows everything, with your own counts.

## Commands

`/wsgs` (or `/wowsimsgearsync`) opens it. Also `/wsgs save <name>`, `/wsgs equip <name>`, `/wsgs unequip [name]`, `/wsgs import`, `/wsgs finder`, `/wsgs inspect`, `/wsgs settings`, `/wsgs shop`, `/wsgs version`, `/wsgs setup`, `/wsgs tour`, `/wsgs discord`, `/wsgs errors`.

No other addons needed. The WowSims Exporter is optional.

## Translations

German, French, Spanish and Chinese are in `Locales\`. If something reads wrong, open an issue or a pull request.

## Help and bugs

Help and chat: the [Mortarworks Discord](https://discord.gg/FcyJtQF74K), where each of my addons has its own help and bugs channels. I'm generalwrex (Natop in game).

Gear Sync isn't made by the WoWSims team, so please don't ask about it in the WoWSims Discord. Bugs can also go in an [issue here on GitHub](https://github.com/generalwrex/WowSimsGearSync/issues) or a comment on [CurseForge](https://www.curseforge.com/wow/addons/wowsims-gear-sync). `/wsgs errors` shows what went wrong, paste that in.
