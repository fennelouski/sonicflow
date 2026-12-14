/* @command
{
  "app": "com.apple.logic10",
  "description": "Sets how far Nudge left and Nudge right move: a bar, beat, division, tick, SMPTE frame, sample, 1 ms or 10 ms. From Apple's Logic Pro key commands (U.S. preset).",
  "id": "logic-nudge-value",
  "inputs": [
    {
      "default": "Beat",
      "key": "value",
      "options": [
        "Bar",
        "Beat",
        "Division",
        "Tick",
        "Frame",
        "Sample",
        "1 ms",
        "10 ms"
      ],
      "prompt": "Nudge by",
      "type": "choice"
    }
  ],
  "name": "Set nudge value",
  "presets": [
    {
      "id": "bar",
      "inputs": {
        "value": "Bar"
      },
      "name": "Nudge by bar"
    },
    {
      "id": "beat",
      "inputs": {
        "value": "Beat"
      },
      "name": "Nudge by beat"
    },
    {
      "id": "division",
      "inputs": {
        "value": "Division"
      },
      "name": "Nudge by division"
    },
    {
      "id": "tick",
      "inputs": {
        "value": "Tick"
      },
      "name": "Nudge by tick"
    },
    {
      "id": "frame",
      "inputs": {
        "value": "Frame"
      },
      "name": "Nudge by frame"
    },
    {
      "id": "sample",
      "inputs": {
        "value": "Sample"
      },
      "name": "Nudge by sample"
    },
    {
      "id": "1-ms",
      "inputs": {
        "value": "1 ms"
      },
      "name": "Nudge by 1 ms"
    },
    {
      "id": "10-ms",
      "inputs": {
        "value": "10 ms"
      },
      "name": "Nudge by 10 ms"
    }
  ],
  "schemaVersion": 1,
  "tags": [
    "editing"
  ],
  "version": 1
}
*/
const keys = { "Bar": "m", "Beat": "b", "Division": "d", "Tick": "t", "Frame": "f", "Sample": "s", "1 ms": "1", "10 ms": "0" };
const k = keys[String(input.value)];
if (!k) throw new Error("Choose Bar, Beat, Division, Tick, Frame, Sample, 1 ms or 10 ms.");
await app("com.apple.logic10").press("ctrl+opt+" + k);
