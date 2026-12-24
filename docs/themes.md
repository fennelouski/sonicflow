# Themes and brand kits

## Themes

A theme is one JSON file holding every visual choice: the design (Console, Studio, Minimal or Touch), light and dark palettes, fonts, density, button shape and corner radius, and layout options. The built-in themes are in `Themes/Builtin`; start from one of them.

```json
{
  "schemaVersion": 1,
  "id": "my-theme",
  "name": "My theme",
  "design": "console",
  "mode": "dark",
  "dark": {
    "background": "#18212A", "surface": "#222E39", "sidebar": "#10171D", "border": "#2C3945",
    "text": "#EDF2F5", "textMuted": "#A4B1BC",
    "accent": "#F2A93B", "accentHover": "#FFC466", "onAccent": "#141517",
    "success": "#4FD1B5", "warning": "#F2A93B", "error": "#FF9B8C", "info": "#8CBBFF"
  },
  "typography": { "uiFont": "IBM Plex Sans", "monoFont": "IBM Plex Mono", "labelFont": "IBM Plex Sans Condensed", "baseSize": 14, "scale": 1.0, "weight": "regular" },
  "density": "regular",
  "buttons": { "shape": "rounded", "cornerRadius": 8, "borderWidth": 1, "labelPosition": "inside", "iconSize": 24, "pressedStyle": "darken", "activeStyle": "outline" },
  "layout": { "showSidebarLabels": true, "hiddenSidebarSections": [], "sidebarOrder": [], "toolbarButtons": [], "switchDecksWithApp": true },
  "feedback": { "clickSounds": false, "haptics": false }
}
```

Add a `light` palette for light mode; without one, the dark palette is used. Of the built-in themes, Studio Dark and Touch High Contrast have only dark colors. An accent picked in Settings is darkened in light mode when it's too pale to read. Import a theme in **Settings > Appearance > Import theme**, or open the file. Every color pair is checked against WCAG AA contrast, and the app tells you which pairs fall short.

Phones and tablets use the same theme. `surfaceCSS` can point to extra CSS for them.

## Brand kits

A brand kit is a folder that gives the app a studio's identity:

```
brand/
  brand.json   display name, welcome text, support contact, theme, locks
  theme.json
  logo.svg
  fonts/       optional
```

Make one on the **Branding** screen. In a team library, the kit lives in the library's `brand/` folder, so every member gets it on the next sync. It can also be copied to Macs by file or by MDM; no rebuild is needed.

Locks stop members from changing a setting: `lockTheme` keeps the kit's theme, `triggers.team` locks team triggers, and `hideCommunityIndex` hides community packs. Admins can always change locked settings.
