/* @command
{
  "app": "com.avid.ProTools",
  "description": "Pins a track by name, from its name's right-click menu, so it stays in view while you scroll. The track must be on screen. From Avid's Pro Tools 2026.4 What's New guide; not yet tried in Pro Tools.",
  "id": "pt-pin-track",
  "inputs": [
    {
      "default": "Lead Vox",
      "key": "track",
      "prompt": "Track name",
      "type": "text"
    }
  ],
  "name": "Pin track by name",
  "requires": {
    "appVersion": ">=2026.4"
  },
  "schemaVersion": 1,
  "tags": [
    "mixing",
    "editing"
  ],
  "version": 1
}
*/
const name = String(input.track || "").trim();
const track = name ? sf.ui.proTools.trackGetByName({ name }).track : null;
if (!track) throw new Error("No track by that name is on screen in the Edit window.");
const tried = [];
for (const item of ["Pin"]) {
  try {
    track.titleButton.popupMenuSelect({ isRightClick: true, menuPath: [item] });
    log(item + ": " + track.name + "");
    return;
  } catch (e) { tried.push(item); }
}
throw new Error("The track name's right-click menu has no " + tried.join(" or ") + ". Pinning needs Pro Tools 2026.4 or later, with the track on screen in the Edit window.");
