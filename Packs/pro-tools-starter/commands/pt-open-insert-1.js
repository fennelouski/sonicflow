/* @command
{
  "app": "com.avid.ProTools",
  "description": "Opens the plug-in in insert A of the selected track. The track must be on screen with Inserts A-E shown in the Edit window.",
  "id": "pt-open-insert-1",
  "name": "Open insert 1",
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
track.buttons.whoseTitle.is("Insert Assignment A").first.elementClick();
