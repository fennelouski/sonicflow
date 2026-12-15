/* @command
{
  "app": "com.avid.ProTools",
  "description": "Puts the plug-ins on inserts A to E of the first selected track onto the same inserts of the other selected tracks, by name. Their settings aren't copied. The tracks must be on screen with Inserts A-E shown in the Edit window. A plug-in already on a target insert stays unless Replace is on. Not yet tried in Pro Tools.",
  "id": "pt-copy-inserts",
  "inputs": [
    {
      "default": false,
      "key": "replace",
      "prompt": "Replace plug-ins already there",
      "type": "bool"
    }
  ],
  "name": "Copy inserts to selected tracks",
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const pt = sf.ui.proTools;
const names = pt.selectedTrackNames;
if (names.length < 2) throw new Error("Select the track to copy from first, then the tracks to copy to.");
const from = pt.trackGetByName({ name: names[0] }).track;
if (!from) throw new Error(names[0] + " isn't on screen. Scroll to it first.");
const slots = ["A", "B", "C", "D", "E"].map((s) => {
  const state = from.buttons.whoseTitle.is("Insert Assignment " + s).first.value.value;
  const name = from.buttons.whoseTitle.is("Insert selector " + s).first.value.value.trim();
  return { slot: s, name: state === "unassigned" ? "" : name };
}).filter((x) => x.name);
if (!slots.length) throw new Error(names[0] + " has no plug-ins on inserts A to E.");
let copied = 0;
for (const name of names.slice(1)) {
  const to = pt.trackGetByName({ name }).track;
  if (!to) { log(name + " isn't on screen, so it was skipped."); continue; }
  for (const { slot, name: plugin } of slots) {
    const busy = to.buttons.whoseTitle.is("Insert Assignment " + slot).first.value.value !== "unassigned";
    if (busy && input.replace !== true) { log(name + " already has a plug-in on insert " + slot + "; left as it is."); continue; }
    await action("ui.popUpFind", to.buttons.whoseTitle.is("Insert selector " + slot).first._p({ name: plugin, replace: input.replace === true }));
    copied += 1;
  }
}
log("Copied " + copied + " insert" + (copied === 1 ? "" : "s") + " from " + names[0] + ".");
