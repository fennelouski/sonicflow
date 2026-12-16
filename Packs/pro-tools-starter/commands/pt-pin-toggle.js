/* @command
{
  "app": "com.avid.ProTools",
  "description": "Pins the selected track at the top of the Edit window, or unpins it if it's pinned, from the track name's right-click menu. From Avid's Pro Tools 2026.4 What's New guide; not yet tried in Pro Tools.",
  "id": "pt-pin-toggle",
  "name": "Pin or unpin selected track",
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
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
const tried = [];
for (const item of ["Pin", "Unpin"]) {
  try {
    track.titleButton.popupMenuSelect({ isRightClick: true, menuPath: [item] });
    log(item + ": " + track.name + "");
    return;
  } catch (e) { tried.push(item); }
}
throw new Error("The track name's right-click menu has no " + tried.join(" or ") + ". Pinning needs Pro Tools 2026.4 or later, with the track on screen in the Edit window.");
