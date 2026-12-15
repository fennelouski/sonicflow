/* @command
{
  "app": "com.avid.ProTools",
  "description": "Commits the selected track up to an insert, 1 to 10, with Commit Up To This Insert on that insert's menu. Pro Tools then opens Commit Tracks, with your last settings. The track must be on screen with that insert's row shown in the Edit window. Not yet tried in Pro Tools.",
  "id": "pt-commit-up-to-insert",
  "inputs": [
    {
      "default": 1,
      "key": "insert",
      "prompt": "Insert (1 to 10)",
      "type": "number"
    }
  ],
  "name": "Commit up to insert",
  "presets": [
    {
      "id": "1",
      "inputs": {
        "insert": 1
      },
      "name": "Up to insert 1"
    },
    {
      "id": "2",
      "inputs": {
        "insert": 2
      },
      "name": "Up to insert 2"
    },
    {
      "id": "3",
      "inputs": {
        "insert": 3
      },
      "name": "Up to insert 3"
    },
    {
      "id": "4",
      "inputs": {
        "insert": 4
      },
      "name": "Up to insert 4"
    },
    {
      "id": "5",
      "inputs": {
        "insert": 5
      },
      "name": "Up to insert 5"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const n = Number(input.insert);
if (!(n >= 1 && n <= 10)) throw new Error("Choose an insert from 1 to 10.");
const slot = "ABCDEFGHIJ"[n - 1];
const track = sf.ui.proTools.selectedTrack;
if (!track) throw new Error("Select a track first.");
for (const title of ["Insert Assignment " + slot, "Insert selector " + slot]) {
  try {
    track.buttons.whoseTitle.is(title).first.popupMenuSelect({ isRightClick: true, menuPath: ["Commit Up To This Insert"] });
    log("Chose Commit Up To This Insert on insert " + n + " of " + track.name + ".");
    return;
  } catch (e) {}
}
throw new Error("Couldn't find Commit Up To This Insert on insert " + n + ". It needs a plug-in on that insert, with Inserts " + (n <= 5 ? "A-E" : "F-J") + " shown in the Edit window.");
