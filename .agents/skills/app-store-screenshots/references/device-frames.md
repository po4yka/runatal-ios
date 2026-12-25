# Optional device frames

Read this file only when the user selects a CSS device frame. The default is frameless.

### IPhone Component (CSS-Only Frame -- Optional)

CSS-only iPhone frame with Dynamic Island. No PNG mockup needed.

```tsx
function IPhone({ src, alt, style, className = "" }: {
  src: string; alt: string; style?: React.CSSProperties; className?: string;
}) {
  return (
    <div className={`relative ${className}`}
      style={{ aspectRatio: "430/932", ...style }}>
      <div style={{
        width: "100%", height: "100%", borderRadius: "13% / 6%",
        background: "linear-gradient(180deg, #1A1A1C 0%, #0E0E10 100%)",
        position: "relative", overflow: "hidden",
        boxShadow: "inset 0 0 0 1px rgba(255,255,255,0.12), 0 12px 48px rgba(0,0,0,0.7)",
      }}>
        {/* Dynamic Island */}
        <div style={{
          position: "absolute", top: "1.6%", left: "50%",
          transform: "translateX(-50%)",
          width: "28%", height: "3.2%",
          borderRadius: "50px", background: "#000",
          zIndex: 20,
        }} />
        {/* Bezel edge highlight */}
        <div style={{
          position: "absolute", inset: 0, borderRadius: "13% / 6%",
          border: "1px solid rgba(255,255,255,0.08)",
          pointerEvents: "none", zIndex: 15,
        }} />
        {/* Side button (right) */}
        <div style={{
          position: "absolute", right: "-1.2%", top: "18%",
          width: "0.8%", height: "8%",
          borderRadius: "0 2px 2px 0",
          background: "linear-gradient(90deg, #2A2A2C, #1A1A1C)",
        }} />
        {/* Volume buttons (left) */}
        <div style={{
          position: "absolute", left: "-1.2%", top: "16%",
          width: "0.8%", height: "4%",
          borderRadius: "2px 0 0 2px",
          background: "linear-gradient(270deg, #2A2A2C, #1A1A1C)",
        }} />
        <div style={{
          position: "absolute", left: "-1.2%", top: "22%",
          width: "0.8%", height: "4%",
          borderRadius: "2px 0 0 2px",
          background: "linear-gradient(270deg, #2A2A2C, #1A1A1C)",
        }} />
        {/* Screen area */}
        <div style={{
          position: "absolute", left: "2.8%", top: "2.4%",
          width: "94.4%", height: "95.2%",
          borderRadius: "10% / 4.6%", overflow: "hidden", background: "#000",
        }}>
          <img src={src} alt={alt}
            style={{ display: "block", width: "100%", height: "100%",
              objectFit: "cover", objectPosition: "top" }}
            draggable={false} />
        </div>
      </div>
    </div>
  );
}
```

### IPad Component (CSS-Only Frame -- Optional)

CSS-only iPad Pro frame with thin bezels and Face ID camera.

```tsx
function IPad({ src, alt, style, className = "", landscape = false }: {
  src: string; alt: string; style?: React.CSSProperties;
  className?: string; landscape?: boolean;
}) {
  const aspectRatio = landscape ? "1366/1024" : "1024/1366";
  return (
    <div className={`relative ${className}`}
      style={{ aspectRatio, ...style }}>
      <div style={{
        width: "100%", height: "100%", borderRadius: "3.6% / 2.8%",
        background: "linear-gradient(180deg, #1A1A1C 0%, #0E0E10 100%)",
        position: "relative", overflow: "hidden",
        boxShadow: "inset 0 0 0 1px rgba(255,255,255,0.1), 0 12px 48px rgba(0,0,0,0.65)",
      }}>
        {/* Face ID camera (top center in portrait) */}
        <div style={{
          position: "absolute",
          ...(landscape
            ? { left: "1%", top: "50%", transform: "translateY(-50%)", width: "0.5%", height: "0.8%" }
            : { top: "0.8%", left: "50%", transform: "translateX(-50%)", width: "0.8%", height: "0.5%" }),
          borderRadius: "50%", background: "#111113",
          border: "1px solid rgba(255,255,255,0.08)", zIndex: 20,
        }} />
        {/* Bezel edge highlight */}
        <div style={{
          position: "absolute", inset: 0, borderRadius: "3.6% / 2.8%",
          border: "1px solid rgba(255,255,255,0.06)",
          pointerEvents: "none", zIndex: 15,
        }} />
        {/* Screen area */}
        <div style={{
          position: "absolute", left: "2.4%", top: "2.4%",
          width: "95.2%", height: "95.2%",
          borderRadius: "1.8% / 1.4%", overflow: "hidden", background: "#000",
        }}>
          <img src={src} alt={alt}
            style={{ display: "block", width: "100%", height: "100%",
              objectFit: "cover", objectPosition: "top" }}
            draggable={false} />
        </div>
      </div>
    </div>
  );
}
```

**Device layout adjustments:**

| Platform | Phone width | Aspect | Notes |
|----------|-------------|--------|-------|
| iPhone | 80-84% | ~430:932 portrait | Standard centered layout |
| iPad | 60-70% | ~3:4 portrait or landscape | Can use landscape for widget showcase |
