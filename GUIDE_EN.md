# FR Racing Rules – setup guide

FR Racing Rules is a free CSP online script for Assetto Corsa servers (works with ACSM, including Race Weekends). It adds race-weekend rules:

- **Parc fermé.** The race starts on the tyre set used for the driver's best qualifying lap, worn as much as it was when the driver last returned to the pit box on it. The compound must be the same. Drivers without a qualifying time get new tyres, without a penalty.
- **Qualifying setup lock.** In the race, the setup from the best qualifying lap applies. Only fuel, tyre pressures and brake bias may change (configurable). A driver with a different setup sees a warning before the start and can go back to the right one. If they don't, they are moved to the pit lane at the start and start from there.
- **Tyre set limit.** A total limit or a limit per compound, for the whole weekend or for each session. Over the limit, the script fits the driver's least worn used set of that compound, and the driver can pick another one. Each used set keeps the wear it had at its last pit stop.

Data from practice and qualifying is kept in an online database (Cloudflare), so the rules survive the server restart between Race Weekend sessions. You can use the author's shared database (you only need a key) or run your own.

It works together with **FR Standing Start**. A driver moved to the pit lane for a wrong setup becomes a normal pit lane starter there, with their own pit exit light.

## 1. Database – pick one

**A. The author's shared database (easiest).** Ask the author for a server key (Patreon: https://www.patreon.com/frmods). The database address is the default, so you only set `STORE_KEY`.

**B. Your own database.** A free Cloudflare account and about 10 minutes, see [worker/README.md](worker/README.md). Then also set `STORE_URL` to your address, and `STORE_KEY` is your `FRR_KEY`.

## 2. Server (ACSM → Extra Options)

Use the same block in **every session** of the weekend:

```ini
[SCRIPT_...]
SCRIPT = "https://raw.githubusercontent.com/zepansrpl-creator/fr-racing-rules/v0.3.0/fr_racing_rules.lua"

[FR_RACING_RULES]
STORE_KEY = your-server-key
EVENT_ID = league-round-5
TYRE_SETS = 4
```

Write `[SCRIPT_...]` exactly like that, with three dots. If you also use FR Standing Start, you'll have two such sections, each with its own address.

**Change `EVENT_ID` for every new weekend.** All sessions of one weekend must use the same value.

## Settings

| Key | Default | Description |
|---|---|---|
| `LANGUAGE` | `EN` | `EN` or `PL` (drivers can switch locally) |
| `STORE_URL` | author's shared database | database address; change it only for your own database |
| `STORE_KEY` | – | server key (from the author) or your own database's `FRR_KEY`. Without it the rules are off. |
| `EVENT_ID` | auto | weekend name, shared by all its sessions |
| `PARC_FERME` | `1` | `1` = race starts on qualifying tyres, `0` = off |
| `SETUP_LOCK` | `1` | `1` = qualifying setup in the race, `0` = off |
| `SETUP_FREE` | `FUEL,PRESSURE_*,FRONT_BIAS` | setup items that may change; `*` at the end matches all items starting like that |
| `TYRE_SETS` | `0` | total tyre set limit, `0` = no limit |
| `TYRE_SETS_COMPOUNDS` | – | per-compound limits, e.g. `S:3,M:2,H:2` (short names as in the game) |
| `TYRE_SETS_SCOPE` | `WEEKEND` | `WEEKEND` = for the whole weekend, `SESSION` = separately in each session |
| `WET_COMPOUNDS` | `W,WET*,RAIN*,INTER*` | wet compound names (as in the game); `*` at the end matches all names starting like that |
| `WET_FREE` | `1` | `1` = wet tyres don't count towards the limit and, when it rains, no parc fermé and no compound penalty; `0` = wet tyres like any other |
| `CHAT_PREFIX` | `FRR>` | start of the script's chat messages |

## How tyre sets are counted

- Every new set of tyres counts: tyres at the start of practice and qualifying, and every tyre change in the pits.
- A set that never went on track (0 km) goes back to the pool when the driver fits another one. For example, the game gives new tyres at the start of qualifying and the driver picks a used set straight away: the new set isn't counted.
- The race starts on the qualifying set (parc fermé), which is not a new set.
- Fitting a used set doesn't use up the limit.
- Wet tyres (`WET_COMPOUNDS`) don't count towards the limit (`WET_FREE = 1`).
- If a driver disconnects and rejoins the same session, the script fits the same set with the same mileage again and doesn't count a new one.

## Choosing a set

Drivers have three ways to choose a set:

1. **Pit box panel.** While the car is stopped in the pit box (including the setup menu), the "Your tyre sets" panel shows in the top right corner. Tiles show how many new sets are left. Each set shows how much tyre is left (%) on each wheel (FL, FR, RL, RR), its mileage, session and flat spots. "Fit" fits it straight away. The set from the best qualifying lap is marked "★ for the race".
2. **The `[` and `]` keys.** In the pit box they switch the fitted set. On track they choose the set for the next pitstop. Bind them to wheel buttons in CSP control settings or in the "FR Racing Rules" window.
3. **Automatically.** Over the limit, the script fits the least worn set of that compound. At a pitstop without a choice: a new set when allowed, otherwise the least worn one.

**Race pitstops.** On track, after pressing `[` or `]` (and always in the pit lane), a "Set for the next pitstop" strip shows. The game's pit menu still sets the compound. If the chosen set has a different compound than the pit menu, the driver gets a warning while still on track.

## Restoring the qualifying setup

- On the best qualifying lap the script stores the whole setup in the database. If the setup has unsaved changes, the driver is reminded to save it in the game too.
- In the race, with a different setup, a "you have → set to" table shows on screen and in the "FR Racing Rules" window, with values as in the game's setup menu.
- "Save the qualifying setup as a file" tries to save `FRR_<weekend>.ini` to the car and track setups folder, so the driver just loads it in the setup menu. If CSP doesn't allow writing the file, use "Copy the setup to the clipboard" or set the values from the table.
- On servers with a fixed setup the setup lock switches itself off.

## Rain

With `WET_FREE = 1`, when it rains, drivers may fit wet tyres before the race. Then there's no parc fermé and no penalty for a compound different from qualifying (the rest of the setup stays locked). If the best qualifying lap was on wets, the race starts without parc fermé and drivers choose the compound freely. On a dry track, starting on wets is a wrong compound, so it's a pit lane start.

## Windows

- **FR Racing Rules** (every driver): weekend, database status, best qualifying time, setup status with the restore table, save/copy setup, tyre sets with % left per wheel and "Fit", next pitstop choice, keys and look. The look settings cover the pit box panel (on/off), plain colours for triple screens and VR, and the position and size of on-screen messages. They are saved on the driver's PC.
- **FR Racing Rules – admin**: all drivers in the database (best time, parc fermé tyres, number of sets, setup: same / different / pit lane start) and the list of pit lane starters with "Copy the list to the clipboard". It refreshes when opened and on "Refresh".

## Server keys (for database owners)

The database owner creates keys at `https://<database-address>/admin` after logging in with the main `FRR_KEY`. Each key has its own data: a server only sees its own drivers. Keys can be disabled at any time. A key is shown only once, because the database stores only its hash.

## Security note

`STORE_KEY` is part of the server config that CSP sends to every driver. Someone determined could extract it and edit their own server's data, but not other servers' data. It is fine for a league among friends. All penalties are posted in the chat with the `FRR>` prefix.

## Licence

© 2026 Maciej Szczepaniak. All rights reserved – see [LICENSE](LICENSE). Free to use on any server, loaded from the official GitHub address. Changing the code, re-hosting it, bundling it with other mods or selling it requires the author's written permission.
