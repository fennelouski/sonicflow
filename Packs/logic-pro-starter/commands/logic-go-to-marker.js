/* @command
{
  "app": "com.apple.logic10",
  "description": "Moves the playhead to marker 1 to 19 and sets the locators, using the numeric keypad keys Apple gives. From Apple's Logic Pro key commands (U.S. preset). Not yet confirmed in Logic.",
  "id": "logic-go-to-marker",
  "inputs": [
    {
      "default": 1,
      "key": "marker",
      "prompt": "Marker number (1 to 19)",
      "type": "number"
    }
  ],
  "name": "Go to marker",
  "presets": [
    {
      "id": "1",
      "inputs": {
        "marker": 1
      },
      "name": "Marker 1"
    },
    {
      "id": "2",
      "inputs": {
        "marker": 2
      },
      "name": "Marker 2"
    },
    {
      "id": "3",
      "inputs": {
        "marker": 3
      },
      "name": "Marker 3"
    },
    {
      "id": "4",
      "inputs": {
        "marker": 4
      },
      "name": "Marker 4"
    },
    {
      "id": "5",
      "inputs": {
        "marker": 5
      },
      "name": "Marker 5"
    },
    {
      "id": "6",
      "inputs": {
        "marker": 6
      },
      "name": "Marker 6"
    },
    {
      "id": "7",
      "inputs": {
        "marker": 7
      },
      "name": "Marker 7"
    },
    {
      "id": "8",
      "inputs": {
        "marker": 8
      },
      "name": "Marker 8"
    },
    {
      "id": "9",
      "inputs": {
        "marker": 9
      },
      "name": "Marker 9"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "editing",
    "transport"
  ],
  "version": 1
}
*/
const n = Number(input.marker);
if (!(Number.isInteger(n) && n >= 1 && n <= 19)) throw new Error("Choose a marker from 1 to 19.");
await app("com.apple.logic10").press(n < 10 ? "num" + n : "ctrl+num" + (n - 10));
