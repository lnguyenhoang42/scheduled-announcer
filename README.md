# scheduled-announcer

A Don't Starve Together server-only mod that announces important events in your world. No cross-compatibility with DS or DSE.

The workshop page is friend-only because my Steam account is limited.

Yes, the icon is misspelled, but no one's gonna notice unless you're told about it.

You can find the config here:
https://github.com/lnguyenhoang42/scheduled-announcer/blob/main/modoverrides.lua

For a local mod, `modoverrides.lua` belongs in the server cluster folder and its key must match the mod folder name (`scheduled-announcer`). For a Workshop mod, use the Workshop ID as the key.

## Installation

### Local mod

1. Download the mod and place its folder in your Don't Starve Together `mods` folder as `scheduled-announcer`:

   - **Download ZIP:** On the GitHub page, click **Code** → **Local** → **Download ZIP**. Extract the ZIP, rename the extracted `scheduled-announcer-main` folder to `scheduled-announcer`, and move it into your `mods` folder.
   - **Git clone:** From inside your `mods` folder, run:

     ```sh
     git clone https://github.com/lnguyenhoang42/scheduled-announcer.git scheduled-announcer
     ```

   The `mods` folder is usually inside your Steam library at `Steam\steamapps\common\...`. The final path should look like:

   - Steam client: `Steam\steamapps\common\Don't Starve Together\mods\scheduled-announcer`
   - Dedicated server: `Steam\steamapps\common\Don't Starve Together Dedicated Server\mods\scheduled-announcer`

2. Enable the mod:

   - **Hosted game:** Open **Host Game** → **Mods** → enable **Scheduled Announcer**. Configure its options there if desired.
   - **Dedicated server:** Add the mod to your server cluster's `modoverrides.lua`:

     ```lua
     return {
         ["scheduled-announcer"] = {
             enabled = true,
             configuration_options = {},
         },
     }
     ```

     The full default configuration is available in [`modoverrides.lua`](modoverrides.lua).

### Steam Workshop

1. Subscribe to the Workshop version, or add its Workshop ID to `dedicated_server_mods_setup.lua` on a dedicated server.
2. Enable it in your server cluster's `modoverrides.lua` using the Workshop ID as the key instead of `scheduled-announcer`.

This is a server-only mod, so clients do not need to install it.

## Features

### Can be disabled via config if too cluttered

- Announces when a boss respawns.
- Announces when a boss spawns.
  - Some bosses have a limited-distance-only trigger, like Spider Queen and Treeguard, due to how many can spawn in a single session.
- Announces full moon, new moon, and lunar storms.
- Announces when rifts open/close and are opening/closing.
- Announces when a boss is killed, with kill counting.
  - The count can be capped at a number via config.
- Announces when a seasonal boss respawns (except the Goose).
- Announces hound and worm attacks.
- Announces when rain starts and ends.
- Announces cave nightmare phases and cycles.

---

Due to the nature of the mod and the lack of client-side functionality, it will take some time to make a proper client-only version.
