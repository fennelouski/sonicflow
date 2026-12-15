/* @command
{
  "app": "com.avid.ProTools",
  "description": "Goes to the marker or memory location before the current one, in number order, which Window > Memory Locations shows: the window opens for a moment and closes again if it was closed. Not yet tried in Pro Tools.",
  "id": "pt-previous-marker",
  "name": "Previous marker",
  "schemaVersion": 1,
  "tags": [
    "editing"
  ],
  "version": 1
}
*/
const to = proTools.stepMarker(-1);
await state.set("protools.selectedMarker", to.number);
log(to.name || `Location ${to.number}`);
