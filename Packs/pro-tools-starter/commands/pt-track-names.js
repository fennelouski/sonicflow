/* @command
{
  "app": "com.avid.ProTools",
  "description": "Reads the names of the tracks shown in the Edit window, and which is selected, for the Tracks deck. Hidden tracks aren't listed. Run it again after adding, renaming, hiding or showing tracks.",
  "id": "pt-track-names",
  "name": "Refresh track names",
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const names = sf.ui.proTools.visibleTrackNames;
await state.set("protools.trackNames", names);
await state.set("protools.selectedTrack", sf.ui.proTools.selectedTrackNames[0] || "");
log(names.length === 1 ? "1 track." : `${names.length} tracks.`);
