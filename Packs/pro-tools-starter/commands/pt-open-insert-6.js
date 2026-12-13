/* @command
{
  "app": "com.avid.ProTools",
  "description": "Opens the plug-in in insert F of the selected track. The track must be on screen with Inserts F-J shown in the Edit window.",
  "id": "pt-open-insert-6",
  "name": "Open insert 6",
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
track.buttons.whoseTitle.is("Insert Assignment F").first.elementClick();
