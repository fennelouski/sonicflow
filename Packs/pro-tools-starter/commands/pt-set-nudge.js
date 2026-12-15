/* @command
{
  "app": "com.avid.ProTools",
  "description": "Sets the nudge value in the Edit window's Grid/Nudge controls, which must be showing. The time scale follows how the value is written: 00:00:00:01.00 is Timecode, 0:00.100 is Min:Secs, 0|0|240 is Bars|Beats and a plain number is samples. Not yet tried in Pro Tools.",
  "id": "pt-set-nudge",
  "inputs": [
    {
      "default": "00:00:00:01.00",
      "key": "value",
      "prompt": "Nudge value",
      "type": "text"
    }
  ],
  "name": "Set nudge",
  "presets": [
    {
      "id": "frame",
      "inputs": {
        "value": "00:00:00:01.00"
      },
      "name": "Nudge 1 frame"
    },
    {
      "id": "second",
      "inputs": {
        "value": "0:01.000"
      },
      "name": "Nudge 1 second"
    },
    {
      "id": "100ms",
      "inputs": {
        "value": "0:00.100"
      },
      "name": "Nudge 100 ms"
    },
    {
      "id": "10ms",
      "inputs": {
        "value": "0:00.010"
      },
      "name": "Nudge 10 ms"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "editing"
  ],
  "version": 1
}
*/
await app("com.avid.ProTools").activate();
const now = proTools.setNudge(input.value);
log(`Nudge is ${now}`);
