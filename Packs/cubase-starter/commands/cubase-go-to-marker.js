/* @command
{
  "app": "com.steinberg.cubase",
  "description": "Moves the playhead to marker 1 to 9, with Shift and the number key. From Steinberg's Cubase Pro 14 manual, Key Commands.",
  "id": "cubase-go-to-marker",
  "inputs": [
    {
      "default": 1,
      "key": "marker",
      "prompt": "Marker number (1 to 9)",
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
    "transport"
  ],
  "version": 1
}
*/
const n = Number(input.marker);
if (!(Number.isInteger(n) && n >= 1 && n <= 9)) throw new Error("Choose a marker from 1 to 9.");
await app("com.steinberg.cubase").press("shift+" + n);
