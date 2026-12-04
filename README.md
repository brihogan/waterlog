# Water Log

A hydration tracker for the **Garmin Instinct 3 Solar (45mm)**. Log every drink
in a couple of button presses — quick-pick sizes, named beverages, or a stepper
for odd amounts — and the watch syncs the running log to a private Google Sheet,
where auto-built charts show your intake and fluid balance through the day. It
also logs fluid *output* ("voids", labeled **Pee-pee** in the UI), so the sheet
captures both sides of the balance — useful when a doctor wants a complete
fluid diary. (The on-watch app is titled **Void Log**.)

Built as a side-loaded Connect IQ **device app** (not a store submission) using
the same toolchain as the [instinct-time](https://github.com/brihogan/instinct-time)
watchface (SDK 9.2.0, your `developer_key.der`).

## On-watch use

The app opens to a **glance-style carousel menu** in a large font: the selected
item sits centered with a white marker on its left, the previous item peeks up
at the circle's level and the next sits near the bottom (wrapping). Navigating
**slides** the list up/down (timer-eased offset over a uniform slot grid; the
sub-display area is masked each frame so sliding labels never bleed into the
circle). The focused item's
icon shows in the upper-right sub-display circle. The left marker spans the item
**and its subtitle** when it has one; items without a subtitle are vertically
centered. (`out` is labeled **Pee-pee**, `in` is **Drink** throughout the UI.)
Menu items are single-line (kept lean so the slide stays smooth — the per-kind
stats live on the **Stats** page now, not inline). **Undo last** still shows its
last-kind subtitle when selected. **Stats** sits just above Pee-pee on open.

1. **Drink** (glass) — quick-pick list **Other / 40 / 20 / 8 oz / Custom**. Any
   amount (or Custom) **opens the stepper pre-filled** at that value so you can
   nudge it ±and press **START** to save — these log as **Water**. **Other**
   opens a submenu of named beverages:
   - **Core Power** (14 oz), **Oikos** (7 oz), **Dr. Pepper Zero** (12 oz) — log
     immediately at that size.
   - **Soda** (12), **Milk** (8), **Juice** (8) — open the stepper pre-filled so
     you can dial in the real amount.
   Each records its beverage name in the Sheet's new **Drink** column (plain
   amounts/Custom default to Water).
2. **Pee-pee** (droplet) — the output logger: a stepper screen with a big
   **centered** number, **^/v chevrons** stacked on the left, and the unit
   (**oz** or **ml**) large in the sub-display circle. **UP/DOWN tapped** =
   +1 oz / +10 ml; **held** = +10 oz / +100 ml (ml values snap to the tens
   place). **START = next** (it does *not* log yet — it advances to Urgency).
   Pee-pee always opens at the **5 oz** default (150 ml in ml mode) — it does
   not remember the last value (Drink/Custom do). Then the **Urgency** screen
   (`!` icon) rates the void **0–3** (default **2**) — **UP/DOWN** change it,
   each level shows a word (**0 Routine / 1 Precaution / 2 Urgent /
   3 Desperate**), and **START = log**. The urgency is recorded in the Out
   tab's **Urgency** column.
3. **Undo last** (back-arrow) — its subtitle shows the last logged kind
   (`[Pee-pee]` / `[Drink]`); confirms (e.g. *"Undo 8 oz Pee-pee?"*) then removes
   the most recent entry **and deletes its row from the Sheet** on the next sync
   (a delete-by-epoch is queued; idempotent server-side, so it's safe whether or
   not the entry had synced, and it retries if you're offline).
4. **History** (clock) — scrollable list of recent entries, newest first
   (`8 oz  Pee-pee` with a `MM-DD HH:MM` stamp).
5. **Sync** (up/down arrows) — pushes any unsynced entries (brief *"Syncing…"*
   toast; *"Already synced"* if nothing is pending).
6. **Settings** (sliders) — toggle **Pee-pee in ml** (off = oz). In ml mode the
   Pee-pee screen reads/adjusts in ml. The watch keeps a whole-number oz for its
   own display, but sends the raw ml to the Sheet, which stores a **precise
   2-decimal oz** (e.g. 300 ml → **10.14 oz**). The Sheet column stays oz.
7. **Clear** (trash) — wipes the log after a confirmation.
8. **Stats** (bar chart) — a read-only page showing, for both Pee-pee and Drink,
   the **time since the last log** (`HH:MM`), today's count, and today's oz. It
   sits just above Pee-pee in the carousel (one **UP** from the default).

After logging, a full-screen confirmation shows a **checkmark** in the
sub-display circle plus four left-aligned lines — a **LOGGED** header, the
label, the amount (large number + small unit), and the time — e.g.
**LOGGED / Pee-pee / 8 oz / 4:47PM** — with that kind's **running today total
(count + oz)** tucked in the lower-right. Then, after 2 seconds (or any press),
the app **exits back to the watch face** (logging is the end of a session).
(Menu/screen icons are drawn in `source/Icons.mc`.)

The app's **launcher icon** (`resources/drawables/launcher_icon.png`, a water
drip above a cup) shows in the watch's app list and is rendered by the system in
the glance/Menu contexts.

`BACK` from any screen returns to the menu; `BACK` on the menu exits the app.

Each entry is tagged `out`/`in` and routed to the matching tab in the Sheet.
The logging screens' footers show today's tally and a `*N` badge for entries
still waiting to sync. Every log is saved to the watch **first**, so logging
always works offline; syncing just pushes whatever is pending.

## Glance

A glance (`source/Glance.mc`, `getGlanceView()` in the app) shows, for
**Pee-pee** and **Drink**, the **hours since the last log** and today's **oz**
(e.g. `Pee-pee 18h 12oz` / `Drink 7h 41oz`); pressing START on it launches the
full app. Add it to the watch's glance loop via **Connect IQ apps → Void Log →
enable glance** (or the watch's glance/widget settings).

Glances run in a tiny memory sandbox (~28 KB) and can't load the whole log, so
the glance reads small cached values (`g_day`/`g_outOz`/`g_inOz` plus the
last-log epochs `g_outLast`/`g_inLast`) that `LogStore.refreshGlanceStats()`
writes on every log and on app open. The oz totals show zero until the app has
run once on the new day (keyed by date); the "hours since" is day-independent.
Requires `minApiLevel` 3.3.0 (raised from 3.2.0 for glance support).

> Scope gotcha: `App.initialize`/`onStart` also run in the glance context, so
> they must **not** reference main-only classes (Syncer, the views) — that
> startup work lives in `getInitialView`, which the glance never calls.

## Build & side-load

```sh
./build.sh                 # -> bin/voidlog.prg
```

To put it on your own watch — the Instinct 3 connects over **MTP** (it does NOT
mount under `/Volumes`, so you can't `cp` to it, and stock `mtp-sendfile` only
writes to the storage root, not a subfolder). The reliable path is the bundled
`send.c` libmtp helper, which drops the `.prg` straight into `GARMIN/Apps`:

```sh
# one-time: brew install libmtp
clang send.c -I"$(brew --prefix libmtp)/include" \
      -L"$(brew --prefix libmtp)/lib" -lmtp -o send

# find the Apps folder id (look for "Garmin > Apps"; was 16777221)
LANG=en_US.UTF-8 "$(brew --prefix libmtp)/bin/mtp-folders"

# push it (storage id auto-detected)
LANG=en_US.UTF-8 ./send bin/voidlog.prg voidlog.prg 16777221
```

Only one MTP session at a time — **quit OpenMTP / Garmin Express first**, or the
device won't connect. Use a real **data** USB cable (charge-only cables make the
watch invisible to the Mac). Then unplug the watch and find **Void Log** in the
watch's Connect IQ apps / activity list. (OpenMTP's GUI — drag the `.prg` into
`GARMIN/Apps` — is the fallback.)

To test without the watch: `./run.sh` (launches the Connect IQ simulator).

## Sync setup

Create a Google Sheet with **Out** and **In** tabs, paste
[`sheet/AppsScript.gs`](sheet/AppsScript.gs) into its Apps Script editor
(Extensions → Apps Script), and deploy it as a **web app** (*Execute as: Me*,
*Who has access: Anyone*). Paste the deployment's `/exec` URL into
[`source/Config.mc`](source/Config.mc) as the compiled-in default — or leave
Config.mc empty and set the URL in the app's settings instead.

The URL is also editable **without recompiling** from Garmin Connect Mobile (or
Garmin Express) → the app's settings → **Sync URL** (defined in
`resources/settings/`). The watch prefers that value and falls back to the
Config.mc default. The endpoint de-dupes by timestamp, so duplicate sends never
create duplicate rows.

Each entry appears in the Sheet's matching tab as `Date/Time (local) | Volume
(oz) | Epoch`, plus named columns: the **In** tab gets a **Drink** column
(beverage name, defaulting to Water) and the **Out** tab gets an **Urgency**
column (0–3). These named columns are matched/created **by header**, so any
columns you add yourself (e.g. a **Day of week** column) are never overwritten.
Sync happens automatically when you log (if the phone + internet
are reachable) and on app open; "Sync now" in the menu forces a retry. Syncing
needs your phone nearby with Garmin Connect running and online.

> The `/exec` URL is effectively a private write key — keep it secret. With
> "Anyone" access, anyone who has the URL could append rows (they can't read
> your data; there's no `doGet`). If it ever leaks, redeploy a new version.

## Charts

A **Charts** tab plots fluid in (Drink) vs out (Pee-pee). The three charts sit
down the **left**; their small data tables live off to the **right** (cols K:M,
O:Q, S:T) so they don't crowd the charts.

- **Today** — a line chart of the *cumulative* oz in vs out by hour for the
  current local day (so you can see balance build through the day; resets at
  midnight).
- **Per day** — a column chart of total oz in vs out for every recorded day.
- **Daily balance** — a column chart of the net gap (Drink in − Pee-pee out)
  for each day. Bars sit above/below zero (above = drank more that day, below =
  voided more) and oscillate around zero instead of climbing.

To create it, paste [`sheet/AppsScript.gs`](sheet/AppsScript.gs) into the
Sheet's Apps Script editor and run **`buildDashboard`** once (authorize it when
prompted). After that it's automatic: `doPost` calls `refreshDashboard()` on
every sync, so new logs (and Undo deletes) update the tables and charts right
away, and an hourly trigger rolls the "Today" view over at midnight even on a
day with no logs yet.

> **Redeploy after editing `doPost`.** The watch posts to a *versioned* web-app
> deployment, so saving the script does **not** change what the watch hits —
> only time-based triggers run the latest saved code. After any change to
> `doPost` (e.g. adding the `refreshDashboard()` call), redeploy: **Deploy →
> Manage deployments → edit (pencil) → Version: New version → Deploy**. The
> `/exec` URL is preserved, so the watch needs no change. Skip this and new
> logs will only reach the charts via the hourly trigger (up to ~1 h late). Dev/test rows (the **Dev** column) are excluded. The
charts read whole columns, so new days/hours appear on their own — move or
resize them freely and a refresh won't reset them.

## Notes / easy tweaks

- **Volume step / default / max**: `MIN_OZ`/`MAX_OZ` and the `adjust()` calls in
  `source/LogView.mc`; default starting value is the last value you used
  (`DEFAULT_OZ = 8` on first run, in `source/LogStore.mc`).
- **Rename the app**: `resources/strings/strings.xml`.
- Data lives in `Application.Storage` and survives app restarts; "Clear all"
  (with confirmation) wipes it.
