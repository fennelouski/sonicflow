/* @command
{
  "app": "com.avid.ProTools",
  "description": "Turns bypass on or off for an insert, 1 to 10, on the selected track. The track must be on screen with that insert's row (A-E or F-J) shown in the Edit window.",
  "id": "pt-bypass-insert",
  "inputs": [
    {
      "default": 1,
      "key": "insert",
      "prompt": "Insert (1 to 10)",
      "type": "number"
    }
  ],
  "name": "Bypass insert",
  "presets": [
    {
      "id": "1",
      "inputs": {
        "insert": 1
      },
      "name": "Insert 1"
    },
    {
      "id": "2",
      "inputs": {
        "insert": 2
      },
      "name": "Insert 2"
    },
    {
      "id": "3",
      "inputs": {
        "insert": 3
      },
      "name": "Insert 3"
    },
    {
      "id": "4",
      "inputs": {
        "insert": 4
      },
      "name": "Insert 4"
    },
    {
      "id": "5",
      "inputs": {
        "insert": 5
      },
      "name": "Insert 5"
    },
    {
      "id": "6",
      "inputs": {
        "insert": 6
      },
      "name": "Insert 6"
    },
    {
      "id": "7",
      "inputs": {
        "insert": 7
      },
      "name": "Insert 7"
    },
    {
      "id": "8",
      "inputs": {
        "insert": 8
      },
      "name": "Insert 8"
    },
    {
      "id": "9",
      "inputs": {
        "insert": 9
      },
      "name": "Insert 9"
    },
    {
      "id": "10",
      "inputs": {
        "insert": 10
      },
      "name": "Insert 10"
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
track.buttons.whoseTitle.is("Insert Assignment " + slot).first.mouseClickElement({ isCommand: true });
