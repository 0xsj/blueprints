# Analytics

Status: implemented in `modules/addons/analytics`, an optional module.
Checked by headless tests under Godot 4.7.2 on 2026-11-25, in the catalog and
in a generated copy of the dungeon run made with `--with analytics`. The file
it writes has not been looked at on a device.

Analytics notes what happens in a game so that its maker can learn how it is
played. It notes nothing until the player says it may, sends nothing anywhere
by itself, and contains no vendor's code. It depends on the app addon.

## Joining a game

The module has an `app_plugin.gd`, so `GameApp` loads it when the game
starts. The game's own code does not mention it.

- It adds a setting, Share play data, which starts off.
- While that setting is on, every event the game reports with
  `GameApp.track` is noted with the time into the session.
- Turning the setting off forgets every note still waiting.

Every blueprint reports when the app starts, when a game is started by the
player and when it finishes, and when a tip is done. The aquarium, which has
no end, reports each goal met instead of a finish.

## AnalyticsLog

- `record(event, details, seconds)` notes an event. Without consent, or for
  an event with no name, it notes nothing and returns false.
- A note is a dictionary with `event`, `at` (seconds into the session, to a
  tenth) and `details`.
- Details are made small and plain before they are kept: at most 12 of
  them, with keys as text and values that are true or false, numbers, or
  text cut to 64 characters. Lists, objects, nothing and numbers that are
  not finite are left out.
- At most 200 notes wait. Beyond that the oldest are dropped, and
  `dropped()` says how many.
- `take(most)` hands over the oldest notes and forgets them.
- Setting `consent` to false forgets what is waiting.

## Sending

- Notes are handed to the sink 20 at a time, and whenever the game is
  paused, loses focus or is closed. `flush()` does it now.
- `sink` is a callable given a list of notes. Replace it to send them to a
  service of your own.
- The sink that ships adds one line of JSON for each note to
  `user://analytics.jsonl`, and starts the file again once it passes 256 KB.
  Nothing leaves the device. It writes nothing when the game was started
  with saving off.

## Not provided

- A service to send to, sign-in, or any identifier for the player or the
  device.
- A consent screen: the setting is in Settings and nothing asks.
- Sampling, retries or sending in the background.
- Ads and purchases, which are the store module's. An offer taken is
  reported by the app like any other event, so it is noted here.
