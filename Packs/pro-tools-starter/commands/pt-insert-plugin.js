/* @command
{
  "app": "com.avid.ProTools",
  "description": "Puts any plug-in on the selected track: the first free insert, A to E, or the one you choose. Finds the plug-in by name wherever your insert menu keeps it, by category, by maker or in a flat list. The track must be on screen with Inserts A-E shown in the Edit window. A plug-in already on a chosen insert stays unless Replace is on.",
  "id": "pt-insert-plugin",
  "inputs": [
    {
      "default": "EQ3 7-Band",
      "key": "plugin",
      "prompt": "Plug-in name",
      "type": "text"
    },
    {
      "default": "First free",
      "key": "slot",
      "options": [
        "First free",
        "A",
        "B",
        "C",
        "D",
        "E"
      ],
      "prompt": "Insert",
      "type": "choice"
    },
    {
      "default": false,
      "key": "replace",
      "prompt": "Replace a plug-in already there",
      "type": "bool"
    }
  ],
  "name": "Insert plug-in",
  "presets": [
    {
      "id": "eq3",
      "inputs": {
        "plugin": "EQ3 7-Band"
      },
      "name": "EQ3 7-Band"
    },
    {
      "id": "dyn3",
      "inputs": {
        "plugin": "Dyn3 Compressor/Limiter"
      },
      "name": "Dyn3 Compressor/Limiter"
    },
    {
      "id": "channel-strip",
      "inputs": {
        "plugin": "Channel Strip"
      },
      "name": "Channel Strip"
    },
    {
      "id": "d-verb",
      "inputs": {
        "plugin": "D-Verb"
      },
      "name": "D-Verb"
    },
    {
      "id": "mod-delay",
      "inputs": {
        "plugin": "Mod Delay III"
      },
      "name": "Mod Delay III"
    },
    {
      "id": "trim",
      "inputs": {
        "plugin": "Trim"
      },
      "name": "Trim"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const plugin = String(input.plugin).trim();
if (!plugin) throw new Error("Name the plug-in to insert, such as EQ3 7-Band.");
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
const wanted = String(input.slot || "First free");
const slot = wanted === "First free"
  ? ["A", "B", "C", "D", "E"].find((s) => track.buttons.whoseTitle.is("Insert Assignment " + s).first.value.value === "unassigned")
  : wanted;
if (!slot) throw new Error("Inserts A to E are all used on " + track.normalizedTrackName + ".");
const selector = track.buttons.whoseTitle.is("Insert selector " + slot).first;
// Finds it by name in the insert menu, however Pro Tools arranges it (Flat List, Category, Manufacturer or both),
// under plugin, multichannel plugin or multi-mono plugin for the track's width.
const path = await action("ui.popUpFind", selector._p({ name: plugin, replace: input.replace === true }));
log("Inserted " + path[path.length - 1] + " on insert " + slot + ".");
