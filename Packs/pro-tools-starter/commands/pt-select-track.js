/* @command
{
  "app": "com.avid.ProTools",
  "description": "Selects a track by name by clicking its name in the Edit window, so it works in any Pro Tools version. The track must be on screen; Select track by name finds tracks that aren't, through Pro Tools Search.",
  "id": "pt-select-track",
  "inputs": [
    {
      "key": "track",
      "prompt": "Track name",
      "type": "text"
    }
  ],
  "name": "Select track",
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const name = String(input.track || "").trim();
if (!name) throw new Error("Name the track.");
sf.ui.proTools.trackSelectByName({ names: [name] });
await state.set("protools.selectedTrack", name);
