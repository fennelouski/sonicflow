/* @command
{
  "app": "com.avid.ProTools",
  "description": "Freezes the selected tracks with Track > Freeze, or unfreezes them if they're frozen. Pro Tools 2023.12 and later. Not yet tried in Pro Tools.",
  "id": "pt-freeze",
  "name": "Freeze or unfreeze tracks",
  "requires": {
    "appVersion": ">=2023.12"
  },
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const pt = sf.ui.proTools;
for (const name of ["Freeze", "Unfreeze"]) {
  const item = pt.getMenuItem("Track", name);
  if (item.exists && item.isEnabled) { item.elementClick(); log("Chose Track > " + name + "."); return; }
}
throw new Error("Track > Freeze is greyed out. Select the tracks to freeze first.");
