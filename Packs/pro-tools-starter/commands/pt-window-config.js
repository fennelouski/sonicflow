/* @command
{
  "app": "com.avid.ProTools",
  "description": "Recalls a window configuration by number, as typing period, the number and asterisk on the numeric keypad does. Save one first in Window > Configurations. From Avid's Pro Tools Shortcuts guide 2025.10.",
  "id": "pt-window-config",
  "inputs": [
    {
      "default": 1,
      "key": "layout",
      "prompt": "Window configuration number",
      "type": "number"
    }
  ],
  "name": "Window layout",
  "presets": [
    {
      "id": "1",
      "inputs": {
        "layout": 1
      },
      "name": "Layout 1"
    },
    {
      "id": "2",
      "inputs": {
        "layout": 2
      },
      "name": "Layout 2"
    },
    {
      "id": "3",
      "inputs": {
        "layout": 3
      },
      "name": "Layout 3"
    },
    {
      "id": "4",
      "inputs": {
        "layout": 4
      },
      "name": "Layout 4"
    },
    {
      "id": "5",
      "inputs": {
        "layout": 5
      },
      "name": "Layout 5"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "mixing",
    "editing"
  ],
  "version": 1
}
*/
const n = String(input.layout).trim();
if (!/^[0-9]{1,2}$/.test(n) || Number(n) < 1) throw new Error("A window configuration is a number from 1 to 99.");
const pt = app("com.avid.ProTools");
await pt.press("num.");
for (const digit of n) await pt.press("num" + digit);
await pt.press("num*");
