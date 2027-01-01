# Rot Can Wait

[![Steam compatibility](https://github.com/Sh00ter0/rot-can-wait/actions/workflows/compatibility.yml/badge.svg?branch=main)](https://github.com/Sh00ter0/rot-can-wait/actions/workflows/compatibility.yml)

[Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3866045788) · [GitHub](https://github.com/Sh00ter0/rot-can-wait) · [Report an issue](https://github.com/Sh00ter0/rot-can-wait/issues)

**Project Zomboid Build 42** · Workshop ID `3866045788` · Mod ID `RotCanWait`

At high farming speeds, a crop can ripen and rot while you're out on a supply run. **Rot Can Wait** lets you keep the growth speed you like and choose how long your crops wait for you.

By default, crops stay at the **final harvest stage for at least 14 in-game days**. You can also pause them as soon as they're ready to pick, or hold either stage indefinitely.

## When should I harvest?

Here's how the two settings work for a crop with seven growth phases.

| Phase | Growth stage | What you can do |
| --- | --- | --- |
| 1–2 | Seedling | Keep the soil watered. |
| 3–4 | Young | Let the crop grow. |
| 5 | Almost ready | Check back soon. |
| **6** | **Ready to harvest** | Pick the produce now, or hold this stage to delay seed production. |
| **7** | **Blooming** | Collect produce and seeds, or hold this stage to delay rot. |

Phase numbers vary by crop. Rot Can Wait uses each crop's own harvest stages. If a crop produces seeds as soon as it's ready to pick, both protection modes work the same way.

> **Want seeds for your next planting?** Choose **Final harvest stage**. On crops with two harvest stages, an indefinite hold at the first stage prevents seeds from forming.

## Sandbox options

Open **Sandbox Options → Rot Can Wait**. Pick a stage with **Protection mode**, then set **Minimum duration (days)**.

| Protection mode | Effect |
| --- | --- |
| Disabled | Restores the game's natural growth and rot timers. |
| First harvest stage | Holds the crop as soon as you can pick it (phase 6 in the example). Once the hold ends, the seed-bearing stage follows its usual schedule. |
| Final harvest stage (default) | Lets seeds develop, then holds the crop before it rots (phase 7 in the example). |

| Minimum duration (days) | Effect |
| --- | --- |
| `0` | Hold the selected stage indefinitely. |
| `1`–`365` | Keep the crop at that stage for at least this many in-game days. The default is `14`. |

The duration is a minimum. If a stage normally lasts 20 days and you choose 14, it still lasts 20 days. Fertilizer and compost cannot shorten a protected stage.

Crops still need water and care. Disease, pests and over-fertilization can still damage them. Food spoils as usual after harvest.

## Multiplayer

Add Workshop ID `3866045788` to `WorkshopItems` and Mod ID `RotCanWait` to `Mods` in your server's `.ini` file. Keep any existing entries.

In `<server-name>_SandboxVars.lua`, edit the existing `RotCanWait` block or add it inside the main `SandboxVars` table. These are the defaults.

```lua
RotCanWait = {
    -- 1 = Disabled, 2 = First harvest stage, 3 = Final harvest stage
    ProtectionMode = 3,
    -- 0 = Indefinite, 1–365 = Minimum duration in game days
    ProtectionDuration = 14,
},
```

For fast-growing crops that wait for you with seeds ready, use `ProtectionMode = 3` and `ProtectionDuration = 0`.

### Changing settings on an existing save

- Switching from an indefinite hold to a timed one starts a full countdown the next time the game checks each protected crop.
- Changing one timed duration to another keeps the original start time. If shortening the duration puts the crop past its deadline, you get 24 in-game hours to harvest.
- Disabling protection restores the original timer. An overdue crop can advance or rot at the next check.

## Removing the mod

1. Back up the world. Start with **Rot Can Wait** enabled until you are ready to switch. Setting protection to Disabled first can discard the records needed for cleanup.
2. Stop the game or server. Replace `RotCanWait` with `RotCanWait_Uninstaller` in the active mods for this save. Keep Workshop ID `3866045788`. Never enable both modules together.
3. Start the world. Check the console or log for `[RotCanWait Uninstaller]`. After **Cleanup completed**, save the world, stop it and remove the uninstaller. Remove the Workshop entry if no longer needed. **Cleanup already completed** means no timers were changed on this startup.
4. If the log says **Incomplete**, keep the module enabled and investigate the pending records before restarting. An unresolved plot may need its original crop mod or a backup. Successful plots are not processed again.

The uninstaller looks up only tracked coordinates in the global farming system, including unloaded plots. It schedules a fresh interval using current growth settings without advancing the crop. At high farming speeds, crops can rot within one in-game hour. It skips obsolete records and leaves unrelated plots alone. It does not repair missing world data. A small completion flag remains in the save. Reinstalling the main mod can create new records for a future cleanup.

### Direct removal without cleanup

**Removing the mod leaves each crop's last saved next-stage timer in place.** A timed hold may therefore outlast the mod. An indefinite hold works by moving the deadline forward at each check. Once the mod is gone, a crop past its natural deadline may advance or rot within about one in-game hour.

Harvest any crops you want to keep before removing the mod. To reset an existing plot afterward, remove the plant and replant it. You can also use admin tools or `-debug` mode to force the next stage. Advancing a crop past its final stage will rot it.

## Compatibility and support

Compatibility with other farming mods isn't guaranteed. I recommend loading Rot Can Wait before other crop or farming mods and testing the combination on a backup save.

Found a bug or a translation error? Leave a [Workshop comment](https://steamcommunity.com/sharedfiles/filedetails/?id=3866045788) or [open a GitHub issue](https://github.com/Sh00ter0/rot-can-wait/issues). Include your game version, crop, protection settings and what happened. For translation issues, include the language and the text you saw.
