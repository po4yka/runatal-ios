# Generator components

Code and layout values for `page.tsx`. Replace the colors with the values that you read from `AppThemePalette.swift`, and the sizes with the current Apple sizes.

### Multi-language: Locale Tabs

Add a `LOCALES` array and locale tabs to the toolbar. Every slide src uses `base` -- no hardcoded paths:

```tsx
const LOCALES = ["en", "ru"] as const; // use whatever langs were defined
type Locale = typeof LOCALES[number];

// In ScreenshotsPage:
const [locale, setLocale] = useState<Locale>("en");
const base = `/screenshots/${locale}`; // Then `/<iphone|ipad>/<theme>/`.

// Toolbar tabs:
{LOCALES.map(l => (
  <button key={l} onClick={() => setLocale(l)}
    style={{ fontWeight: locale === l ? 700 : 400 }}>
    {l.toUpperCase()}
  </button>
))}

// In every slide -- unchanged between single and multi-language:
<Screenshot src={`${base}/iphone/${theme}/home.png`} alt="Home" />
```

### Font Setup

```tsx
// src/app/layout.tsx
import { Inter, Source_Serif_4 } from "next/font/google";
const sans = Inter({ subsets: ["latin"], variable: "--font-sans" });
const serif = Source_Serif_4({
  subsets: ["latin"], weight: ["400", "600"], variable: "--font-serif",
});

export default function Layout({ children }: { children: React.ReactNode }) {
  return <html><body className={`${sans.variable} ${serif.variable}`}
    style={{ fontFamily: "var(--font-sans)" }}>{children}</body></html>;
}
```

### Screenshot Component (Frameless -- Default)

The default renders the app screenshot in a styled container with no device chrome.

```tsx
function Screenshot({ src, alt, style, className = "" }: {
  src: string; alt: string; style?: React.CSSProperties; className?: string;
}) {
  return (
    <div className={`relative ${className}`}
      style={style}>
      <div style={{
        width: "100%",
        borderRadius: "3.5%", overflow: "hidden",
        boxShadow: "0 8px 40px rgba(0,0,0,0.3)",
      }}>
        <img src={src} alt={alt}
          style={{ display: "block", width: "100%", height: "auto" }}
          draggable={false} />
      </div>
    </div>
  );
}
```

### Typography (Resolution-Independent)

All sizing relative to canvas width W:

| Element | Size | Weight | Line Height | Font |
|---------|------|--------|-------------|------|
| Category label | `W * 0.032` | 500 (medium) | default | Inter |
| Headline | `W * 0.085` to `W * 0.10` | 700 (bold) | 1.0 | Inter |
| Hero headline | `W * 0.10` to `W * 0.11` | 700 (bold) | 0.92 | Inter |
| Decorative rune text | `W * 0.06` | 400 | 1.2 | (rendered via screenshot, not web font) |

Use Inter for all headlines and labels (web fallback for SF Pro). Source Serif 4 for any quote body text shown outside of screenshots.

### Phone Placement Patterns

Use a different pattern for adjacent slides:

**Centered phone** (hero, single-feature):
```
bottom: 0, width: "80-84%", translateX(-50%) translateY(12-14%)
```

**Two phones layered** (comparison):
```
Back: left: "-8%", width: "65%", rotate(-4deg), opacity: 0.55
Front: right: "-4%", width: "80%", translateY(10%)
```

**Three phones** (theme showcase slide):
```
Left: left: "2%", width: "38%", rotate(-4deg), opacity: 0.7
Center: left: "50%", translateX(-50%), width: "44%", zIndex: 2
Right: right: "2%", width: "38%", rotate(4deg), opacity: 0.7
```

**Phone + floating elements** (only if the user gave UI element images):
```
Cards should NOT block the phone's main content.
Position at edges, slight rotation (2-5deg), drop shadows.
If distracting, push partially off-screen or make smaller.
```

### Glassmorphism Decorative Elements

The app's signature aesthetic is frosted glass. Incorporate this into slide backgrounds:

```tsx
// Frosted glass card overlay (decorative)
<div style={{
  position: "absolute",
  background: "rgba(255, 255, 255, 0.06)",
  backdropFilter: "blur(24px)",
  WebkitBackdropFilter: "blur(24px)",
  borderRadius: "18px",
  border: "1px solid rgba(255, 255, 255, 0.08)",
}} />
```

Use glass overlays sparingly -- they add depth without competing with the screenshot content.
