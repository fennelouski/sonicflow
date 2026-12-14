/* @command
{
  "app": "com.ableton.live",
  "description": "Turns track 1 to 8 on or off, with the F1 to F8 keys Live gives. From Ableton's Live 12 manual, Live Keyboard Shortcuts.",
  "id": "live-track-on-off",
  "inputs": [
    {
      "default": 1,
      "key": "track",
      "prompt": "Track number (1 to 8)",
      "type": "number"
    }
  ],
  "name": "Track on or off",
  "presets": [
    {
      "id": "1",
      "inputs": {
        "track": 1
      },
      "name": "Track 1"
    },
    {
      "id": "2",
      "inputs": {
        "track": 2
      },
      "name": "Track 2"
    },
    {
      "id": "3",
      "inputs": {
        "track": 3
      },
      "name": "Track 3"
    },
    {
      "id": "4",
      "inputs": {
        "track": 4
      },
      "name": "Track 4"
    },
    {
      "id": "5",
      "inputs": {
        "track": 5
      },
      "name": "Track 5"
    },
    {
      "id": "6",
      "inputs": {
        "track": 6
      },
      "name": "Track 6"
    },
    {
      "id": "7",
      "inputs": {
        "track": 7
      },
      "name": "Track 7"
    },
    {
      "id": "8",
      "inputs": {
        "track": 8
      },
      "name": "Track 8"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const n = Number(input.track);
if (!(Number.isInteger(n) && n >= 1 && n <= 8)) throw new Error("Choose a track from 1 to 8.");
await app("com.ableton.live").press("f" + n);
