/* @command
{
  "app": "com.steinberg.nuendo",
  "description": "Sets marker 1 to 9 at the playhead, with Command and the number key. From Steinberg's Cubase Pro 14 manual, Key Commands.",
  "id": "nuendo-set-marker",
  "inputs": [
    {
      "default": 1,
      "key": "marker",
      "prompt": "Marker number (1 to 9)",
      "type": "number"
    }
  ],
  "name": "Set marker",
  "presets": [
    {
      "id": "1",
      "inputs": {
        "marker": 1
      },
      "name": "Set marker 1"
    },
    {
      "id": "2",
      "inputs": {
        "marker": 2
      },
      "name": "Set marker 2"
    },
    {
      "id": "3",
      "inputs": {
        "marker": 3
      },
      "name": "Set marker 3"
    },
    {
      "id": "4",
      "inputs": {
        "marker": 4
      },
      "name": "Set marker 4"
    },
    {
      "id": "5",
      "inputs": {
        "marker": 5
      },
      "name": "Set marker 5"
    },
    {
      "id": "6",
      "inputs": {
        "marker": 6
      },
      "name": "Set marker 6"
    },
    {
      "id": "7",
      "inputs": {
        "marker": 7
      },
      "name": "Set marker 7"
    },
    {
      "id": "8",
      "inputs": {
        "marker": 8
      },
      "name": "Set marker 8"
    },
    {
      "id": "9",
      "inputs": {
        "marker": 9
      },
      "name": "Set marker 9"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "editing"
  ],
  "version": 1
}
*/
const n = Number(input.marker);
if (!(Number.isInteger(n) && n >= 1 && n <= 9)) throw new Error("Choose a marker from 1 to 9.");
await app("com.steinberg.nuendo").press("cmd+" + n);
