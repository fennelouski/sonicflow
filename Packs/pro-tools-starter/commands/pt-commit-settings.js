/* @command
{
  "app": "com.avid.ProTools",
  "description": "Commits the selected tracks or the edit selection with the Commit Tracks settings you choose, then clicks OK. Source Tracks set to Delete removes the originals. Not yet tried in Pro Tools.",
  "id": "pt-commit-settings",
  "inputs": [
    {
      "default": "Selected Tracks",
      "key": "commit",
      "options": [
        "Selected Tracks",
        "Edit Selection"
      ],
      "prompt": "Commit",
      "type": "choice"
    },
    {
      "default": "Hide and Make Inactive",
      "key": "source",
      "options": [
        "Hide and Make Inactive",
        "Make Inactive",
        "Delete",
        "Do Nothing"
      ],
      "prompt": "Source tracks",
      "type": "choice"
    },
    {
      "default": false,
      "key": "consolidate",
      "prompt": "Consolidate clips",
      "type": "bool"
    },
    {
      "default": false,
      "key": "volumeMute",
      "prompt": "Render volume and mute automation",
      "type": "bool"
    },
    {
      "default": false,
      "key": "pan",
      "prompt": "Render pan automation",
      "type": "bool"
    },
    {
      "default": true,
      "key": "sends",
      "prompt": "Copy sends",
      "type": "bool"
    },
    {
      "default": true,
      "key": "groups",
      "prompt": "Copy group assignments",
      "type": "bool"
    },
    {
      "default": true,
      "key": "insertAfter",
      "prompt": "Insert after the last selected track",
      "type": "bool"
    },
    {
      "default": false,
      "key": "offline",
      "prompt": "Commit offline",
      "type": "bool"
    }
  ],
  "name": "Commit with settings",
  "presets": [
    {
      "id": "hide",
      "inputs": {
        "source": "Hide and Make Inactive"
      },
      "name": "Commit and hide the source"
    },
    {
      "id": "keep",
      "inputs": {
        "source": "Do Nothing"
      },
      "name": "Commit and keep the source"
    },
    {
      "id": "selection",
      "inputs": {
        "commit": "Edit Selection",
        "consolidate": true
      },
      "name": "Commit the edit selection"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const pt = sf.ui.proTools;
const item = pt.getMenuItem("Track", "Commit...");
if (!item.exists || !item.isEnabled) throw new Error("Track > Commit is greyed out. Select the tracks to commit first.");
item.elementClick();
const win = pt.windows.whoseTitle.is("Commit Tracks").first;
win.elementWaitFor({ timeout: 3000 });
const pops = win.popupButtons.allItems;
if (pops.length < 2) throw new Error("Commit Tracks didn't show its Commit and Source Tracks menus.");
pops[0].popupMenuSelect({ menuPath: [input.commit] });
pops[1].popupMenuSelect({ menuPath: [input.source] });
const boxes = [["consolidate", "Consolidate Clips"], ["volumeMute", "Volume and Mute"], ["pan", "Pan"], ["sends", "Sends"], ["groups", "Group Assignments"], ["insertAfter", "Insert After Last Selected Track"], ["offline", "Offline"]];
for (const [key, title] of boxes) {
  const box = win.checkBoxes.whoseTitle.is(title).first;
  if (!box.exists) { log(title + " isn't in this Commit Tracks window, so it was left as it is."); continue; }
  box.checkboxSet({ targetValue: input[key] === true ? "Enable" : "Disable" });
}
win.buttons.whoseTitle.is("OK").first.elementClick();
log("Committed with " + input.commit + ", source tracks: " + input.source + ".");
