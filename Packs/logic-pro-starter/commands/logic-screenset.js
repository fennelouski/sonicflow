/* @command
{
  "app": "com.apple.logic10",
  "description": "Recalls screenset 1 to 9 with its number key, as Logic's global key commands do. Make a screenset first: arrange the windows, then choose it from the Screenset menu. From Apple's Logic Pro key commands (U.S. preset). Not yet confirmed in Logic.",
  "id": "logic-screenset",
  "inputs": [
    {
      "default": 1,
      "key": "screenset",
      "prompt": "Screenset number (1 to 9)",
      "type": "number"
    }
  ],
  "name": "Screenset",
  "presets": [
    {
      "id": "1",
      "inputs": {
        "screenset": 1
      },
      "name": "Screenset 1"
    },
    {
      "id": "2",
      "inputs": {
        "screenset": 2
      },
      "name": "Screenset 2"
    },
    {
      "id": "3",
      "inputs": {
        "screenset": 3
      },
      "name": "Screenset 3"
    },
    {
      "id": "4",
      "inputs": {
        "screenset": 4
      },
      "name": "Screenset 4"
    },
    {
      "id": "5",
      "inputs": {
        "screenset": 5
      },
      "name": "Screenset 5"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "editing",
    "mixing"
  ],
  "version": 1
}
*/
const n = Number(input.screenset);
if (!(Number.isInteger(n) && n >= 1 && n <= 9)) throw new Error("Choose a screenset from 1 to 9.");
await app("com.apple.logic10").press(String(n));
