/* @command
{
  "app": "com.avid.ProTools",
  "description": "Reads the session's markers from Window > Memory Locations, asks which one by name and goes to it. Not yet tried in Pro Tools.",
  "id": "pt-choose-marker",
  "name": "Go to marker by name",
  "schemaVersion": 1,
  "tags": [
    "editing"
  ],
  "version": 1
}
*/
const markers = proTools.markers();
await state.set("protools.markers", markers.map((m) => ({ title: m.name || `Location ${m.number}`, number: m.number })));
const marker = await choose("Go to which marker?", [], { fromState: "protools.markers" });
proTools.goToMarker(marker.number);
await state.set("protools.selectedMarker", marker.number);
