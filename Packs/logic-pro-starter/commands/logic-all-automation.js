/* @command
{
  "app": "com.apple.logic10",
  "description": "Sets every track's automation to Off, Read, Touch or Latch. From Apple's Logic Pro key commands (U.S. preset).",
  "id": "logic-all-automation",
  "inputs": [
    {
      "default": "Read",
      "key": "mode",
      "options": [
        "Off",
        "Read",
        "Touch",
        "Latch"
      ],
      "prompt": "Automation mode",
      "type": "choice"
    }
  ],
  "name": "Automation mode for all tracks",
  "presets": [
    {
      "id": "off",
      "inputs": {
        "mode": "Off"
      },
      "name": "Off"
    },
    {
      "id": "read",
      "inputs": {
        "mode": "Read"
      },
      "name": "Read"
    },
    {
      "id": "touch",
      "inputs": {
        "mode": "Touch"
      },
      "name": "Touch"
    },
    {
      "id": "latch",
      "inputs": {
        "mode": "Latch"
      },
      "name": "Latch"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "mixing"
  ],
  "version": 1
}
*/
const keys = { Off: "o", Read: "r", Touch: "t", Latch: "l" };
const k = keys[String(input.mode)];
if (!k) throw new Error("Choose Off, Read, Touch or Latch.");
await app("com.apple.logic10").press("ctrl+shift+cmd+" + k);
