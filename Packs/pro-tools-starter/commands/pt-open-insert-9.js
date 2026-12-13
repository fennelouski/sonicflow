/* @command
{
  "app": "com.avid.ProTools",
  "description": "Opens the plug-in in insert I of the selected track. The track must be on screen with Inserts F-J shown in the Edit window.",
  "id": "pt-open-insert-9",
  "name": "Open insert 9",
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
track.buttons.whoseTitle.is("Insert Assignment I").first.elementClick();
