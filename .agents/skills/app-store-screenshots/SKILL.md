---
name: app-store-screenshots
description: Use when creating or updating App Store screenshots or other store listing images for Runic Quotes on iPhone and iPad.
---

# App Store screenshots

Build a small Next.js page that renders each screenshot as an advertisement and exports it as JPEG with `html-to-image`. Each slide sells one idea. The work is done when each exported file passes the checks at the end of this file.

## Sources of truth

Read these before you plan. Do not copy their values from memory.

| Fact | Source |
|------|--------|
| Features | `README.md`, section "What Ships"; `RunicQuotes/Views/CreateEditQuoteView.swift`, `ShareQuoteView.swift` and `CollectionsView.swift`; `RunicQuotes/Models/Enums/AppTheme.swift` |
| Colors | `RunicQuotes/Utilities/AppThemePalette.swift`: `background`, `primaryText`, `accent`, `surface`, `surfaceElevated`, `runeText`. Each theme (Obsidian, Parchment, Nordic Dawn) has a dark and a light palette |
| Runic fonts | `RunicQuotes/Resources/Fonts/` |
| Export sizes | Apple's page: https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications |

Use Inter as the web replacement for SF Pro, and Source Serif 4 for quote text.

## Ask the user

Ask in one message, with the defaults, and ask only for what the request does not give:

1. App screen captures, one set for each device and theme that the slides use. A "three themes" slide needs the same screen in each theme. If there are none, offer to capture them from a simulator whose native size is a current accepted size (`xcrun simctl list devices available`).
2. Number of slides, 10 or fewer for each device type.
3. Theme and appearance. The default is Obsidian, dark.
4. Languages. The default is English.
5. Optional images of UI elements for decoration.
6. Frameless (default) or a CSS device frame.
7. Subtitle, 30 characters or fewer. A suggestion: "Ancient runes. Daily wisdom."

Decide the backgrounds, decoration and typography yourself.

## Plan and copy

Possible slides: hero, three scripts, live transliteration, historical translation with evidence and sources, widgets, create a quote, share as image, three themes, collections. Put the strongest slide first, because it shows in search results.

- Write the headlines and get them approved before you build layouts. For rules and examples, read `references/copy.md`.
- Use a different layout for adjacent slides, and one or two slides in a contrasting theme.

## Build

Create the generator in a new directory outside this repository, or at a path that the user names. The repository root is an Xcode project.

```bash
npx create-next-app@latest runic-screenshots --typescript --tailwind --app --src-dir --no-eslint --import-alias "@/*"
```

Then add `html-to-image`. If the user has a different package manager, use it.

- Keep the generator in one `page.tsx`, with captures in `public/screenshots/<locale>/<iphone|ipad>/<theme>/`.
- Add controls for device, size, theme and locale, and an "Export all" button.
- Render a scaled preview, and an offscreen copy at the export size.
- For the locale switch, fonts, screenshot container, type scale, placement and glass effects, read `references/generator.md`.
- If the user selected a device frame, read `references/device-frames.md`.

## Export

```typescript
el.style.left = "0px"; // The element must be on-screen during capture.
const opts = { width: W, height: H, pixelRatio: 1, quality: 1, cacheBust: true, backgroundColor: theme.background };
await toJpeg(el, opts); // The first call loads fonts and images. Without it, the export can be blank.
const dataUrl = await toJpeg(el, opts);
el.style.left = "-9999px";
```

- Use JPEG, which has no alpha channel. Apple rejects images with one, and a canvas PNG can keep it even with an opaque background.
- Use `position: absolute` for the offscreen container, and set `fontFamily` on it.
- Wait 300 ms between exports.
- Name the files `<device>-<theme>-<NN>-<slide>-<W>x<H>.jpg`.

## Checks

Open the exported files, not only the preview page:

- The pixel size is an accepted size for that device. iPad files can be portrait or landscape.
- The file has no alpha channel (`sips -g hasAlpha <file>`).
- Text and images are not cut, and glass effects are visible.
- The headline is readable at thumbnail size.
- The app UI is real and current. iPhone and iPad slides each use captures from their own device.
- The copy has no price, "free", ranking or award claim.

In the reply, give the order of the slides, the devices and sizes, and each assumption about copy or missing assets.
