/* @command
{
  "app": "com.avid.ProTools",
  "description": "Opens the plug-in in insert G of the selected track. The track must be on screen with Inserts F-J shown in the Edit window.",
  "id": "pt-open-insert-7",
  "name": "Open insert 7",
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
track.buttons.whoseTitle.is("Insert Assignment G").first.elementClick();
