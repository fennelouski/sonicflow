/* @command
{
  "app": "com.avid.ProTools",
  "description": "Recalls a memory location by number, as typing period, the number and period on the numeric keypad does.",
  "id": "pt-memory-location",
  "inputs": [
    {
      "default": 1,
      "key": "location",
      "prompt": "Memory location number",
      "type": "number"
    }
  ],
  "name": "Go to memory location",
  "presets": [
    {
      "id": "1",
      "inputs": {
        "location": 1
      },
      "name": "Location 1"
    },
    {
      "id": "2",
      "inputs": {
        "location": 2
      },
      "name": "Location 2"
    },
    {
      "id": "3",
      "inputs": {
        "location": 3
      },
      "name": "Location 3"
    },
    {
      "id": "4",
      "inputs": {
        "location": 4
      },
      "name": "Location 4"
    },
    {
      "id": "5",
      "inputs": {
        "location": 5
      },
      "name": "Location 5"
    },
    {
      "id": "6",
      "inputs": {
        "location": 6
      },
      "name": "Location 6"
    },
    {
      "id": "7",
      "inputs": {
        "location": 7
      },
      "name": "Location 7"
    },
    {
      "id": "8",
      "inputs": {
        "location": 8
      },
      "name": "Location 8"
    },
    {
      "id": "9",
      "inputs": {
        "location": 9
      },
      "name": "Location 9"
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
const n = String(input.location).trim();
if (!/^[0-9]{1,5}$/.test(n)) throw new Error("A memory location is a number, such as 3.");
const pt = app("com.avid.ProTools");
await pt.press("num.");
for (const digit of n) await pt.press("num" + digit);
await pt.press("num.");
