# WoWSims Gear Sync

The in-game companion to [wowsims.com](https://www.wowsims.com/forever/) for WoW Forever.

Work out your gear on the site, use Export > JSON there, paste it into Gear Sync and it shows you which pieces you're wearing, which are in your bags or bank, and which you don't have yet. Then equip what you have, save it as a set, or see what you still need. It reads the rest of the plan too: talents, professions, consumables and the buffs the sim assumed.

Finding upgrades stays on the site. Gear Sync never weighs or scores gear.

- **Gear Sets**: save what you're wearing, equip a set again (out of combat), edit, delete. Each set shows on a paper doll with where every piece is. With no set picked it points out missing enchants and empty sockets on what you wear (setting).
- **From wowsims.com**: paste the site's JSON, the sim's saved gear sets or talent builds (text starting with `wowsims-saved`), or the WowSims exporter's text. Equip what you have, save it as a set.
- **Plan**: the plan's class (with a warning when it isn't yours), talents compared with yours, professions, consumables with how many you have in your bags and bank (and Take from bank), and the buffs the sim assumed.
- **Talents**: the plan's trees like the talent window, compared with yours. Learn these talents spends unspent points on the build; it never resets anything.
- **Still need**: items you don't have yet, enchants or gems the plan has that yours don't, and the plan's consumables not in your bags. Shift-click to link, or copy the list.
- **Send sets to wowsims.com**: all your sets as one saved-data text for the sim's saved data import.
- **Inspect**: inspect your target to see their gear and talents. The last ten stay on your computer; save one as a set or see what you'd still need.
- **Bank**: items in your bank count too, remembered from your last visit (setting).
- **Sim it**: with the WowSims exporter installed, puts the gear on and opens the exporter with it, ready to paste into the site.
- **Settings**: character window button, minimap button, chat messages, bank memory, the gear check, and a short tour (it also runs the first time you open the window).

Gear sets stay on your own computer. Gear Sync doesn't send anything to other players.

`/wsgs` opens it. Also `/wsgs save <name>`, `/wsgs equip <name>`, `/wsgs import`, `/wsgs inspect`, `/wsgs tour`, `/wsgs errors`.

No other addons needed. The WowSims exporter is optional.
