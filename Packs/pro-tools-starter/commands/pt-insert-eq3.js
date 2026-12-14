/* @command
{
  "app": "com.avid.ProTools",
  "description": "Puts EQ3 7-Band on the first free insert, A to E, of the selected track. The track must be on screen with Inserts A-E shown in the Edit window.",
  "id": "pt-insert-eq3",
  "name": "Insert EQ3",
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 2
}
*/
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
const slot = ["A", "B", "C", "D", "E"].find((s) => track.buttons.whoseTitle.is("Insert Assignment " + s).first.value.value === "unassigned");
if (!slot) throw new Error("Inserts A to E are all used on " + track.normalizedTrackName + ".");
const selector = track.buttons.whoseTitle.is("Insert selector " + slot).first;
try {
  selector.popupMenuSelect({ menuPath: ["plugin", "EQ", "EQ3 7-Band (mono)"] });
} catch (e) {
  // Stereo tracks list stereo plug-ins under "multichannel plugin".
  selector.popupMenuSelect({ menuPath: ["multichannel plugin", "EQ", "EQ3 7-Band (stereo)"] });
}
