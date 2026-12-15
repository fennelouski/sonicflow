/* @command
{
  "app": "com.avid.ProTools",
  "description": "Reads the session's markers and memory locations from Window > Memory Locations, for the Markers deck: each gets a key with its name that goes to it. The window opens for a moment and closes again if it was closed. Run it again after adding or renaming markers. Not yet tried in Pro Tools.",
  "id": "pt-marker-names",
  "name": "Refresh markers",
  "schemaVersion": 1,
  "tags": [
    "editing",
    "mixing"
  ],
  "version": 1
}
*/
const markers = proTools.markers();
await state.set("protools.markers", markers.map((m) => ({ title: m.name || `Location ${m.number}`, number: m.number })));
const selected = markers.find((m) => m.selected);
await state.set("protools.selectedMarker", selected ? selected.number : 0);
log(markers.length === 1 ? "1 marker." : `${markers.length} markers.`);
