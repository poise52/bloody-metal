# DESIGN.md - bloody-metal

## Context (from discovery)

- Artifact type: editorial dark developer-library launch landing page
- Positioning: technical, systems-level, unpretentious
- Audience: systems programmers, graphics engineers, and Blood language early adopters on Apple Silicon | Primary action: get started (`#install`) or inspect source on GitHub
- Adjectives: sharp, molten, zero-chrome, architectural, honest
- Visual word translations:
  - sharp -> hairline 1px dividers, upright condensed display serif, zero diffuse drop shadows, tight letter spacing
  - molten -> crimson accent (`#e3142b` / `#ff3044`) blazing strictly inside the hero knockout wordmark video and key serif metrics
  - zero-chrome -> no boxed SaaS feature cards, no nested card frames, no glassmorphism, edge-bleeding screenshots
  - architectural -> asymmetric `34vw / 1fr` desktop showcase grid, strict `tabular-nums` alignment, measured section spacing
  - honest -> only verified Apple M4 metrics, explicit footnote disclaiming Swift/Rust comparisons, direct hardware/SDK quirk disclosure
- Aesthetic essence (3 words): obsidian, molten, architectural
- Single-minded proposition: native Metal 4 (`MTL4*`) bindings written directly in Blood with linear GPU handles, zero-alloc frame loops, and `236 KB–481 KB` binaries.
- References: admire `bloodify.awesamarth.dev` (scroll-driven `mix-blend-mode: multiply` video knockout hero, zero-card hairline editorial pacing, flush-right asymmetric screenshot rows); avoid generic dark-mode SaaS templates (indigo glow grids, rounded card trios, fake terminal mockups, pulsing status dots).
- Mode: dark only (intentional cinema-room dark editorial mode) | Density: airy between sections, balanced inside tables and code explorer
- Constraints: standalone static HTML/CSS/JS inside `site/` for GitHub Pages; zero build step; zero external JS dependencies; WCAG 2.2 AA; responsive from `390px` to ultrawide.

## Aesthetic

- Direction: bespoke editorial metal-systems monograph (inspired by `bloodify.awesamarth.dev`)
- Defining trait: pure hairline horizontal rules (`border-top: 1px solid var(--line)`) organize the entire vertical rhythm instead of boxes or cards.
- Signature move: scroll-driven `mix-blend-mode: multiply` hero knockout wordmark (`BLOODY METAL` on a `180svh` scroll track with a sticky `100svh` stage) where `media/hero_bg.mp4` blazes strictly inside the upright serif letterforms against `#000` and resolves into crisp warm off-white `#f6efec` as the reader scrolls into the launch film.

## Typography

- Display: `Instrument Serif` (regular `400`, upright only, never italic) | source: Google Fonts | license: OFL | fallback: `"Iowan Old Style", Georgia, serif`
  - Deliberate note: upright condensed proportions (`scaleX(0.92)` on the giant knockout wordmark) maximize molten video surface inside the vertical strokes while avoiding the default italic-serif startup-hero cliché.
- Body / UI: `IBM Plex Sans` (`400`, `500`, `600`) | source: Google Fonts | license: OFL | fallback: `"Avenir Next", "Helvetica Neue", sans-serif`
- Mono: `JetBrains Mono` (`400`, `500`) | source: Google Fonts | license: OFL | fallback: `ui-monospace, SFMono-Regular, Menlo, monospace`
- Scale: ratio `1.25` (Major Third) for UI steps with editorial display jumps, base `18px` body (`16px` on narrow viewports)
  - `wordmark`: `clamp(4.2rem, 16.5vw, 15.5rem)` | `0.86` | sticky hero knockout `BLOODY METAL`
  - `h1`: `clamp(1.6rem, 2.8vw, 2.35rem)` | `1.2` | hero single-sentence positioning statement
  - `h2`: `clamp(2.4rem, 5vw, 4.2rem)` | `0.98` | section headings
  - `h3`: `clamp(1.6rem, 2.5vw, 2.3rem)` | `1.04` | demo showcase titles & closing subheadings
  - `body`: `1.125rem` (`18px`) | `1.55` | prose (`max-width: 66ch`)
  - `small`: `0.875rem` (`14px`) | `1.5` | nav links, captions, table notes, buttons
  - `micro`: `0.75rem` (`12px`) | `1.4` | code tab meta, footnotes (never below `12px`)
- Numerals: `font-variant-numeric: tabular-nums` on every metric, tick count, binary size, and table column.

## Color

- Strategy: pure warm-obsidian dark ground with a single molten crimson brand accent, zero purple/indigo/violet anywhere. Small interactive accent text uses a slightly brighter crimson sibling (`--accent-text`) so body-sized contrast clears `4.5:1`.
- Distribution: ~78% obsidian neutrals / ~14% warm bone & taupe typography / ~8% molten crimson accent.
- Palette (role -> OKLCH | hex):
  - `bg`: `oklch(0.088 0.009 12)` | `#050304` (page canvas, warm near-black)
  - `mask`: `#000000` (used exclusively on `.knockout-mask` because `mix-blend-mode: multiply` mathematically requires zero luminance to block the video outside letterforms)
  - `surface`: `oklch(0.145 0.015 10)` | `#0f0a0c` (code explorer surface, `<video>` frame backing)
  - `surface-elevated`: `oklch(0.185 0.018 12)` | `#181013` (hover/active surfaces, copy button rest)
  - `fg`: `oklch(0.957 0.011 35)` | `#f6efec` (warm off-white primary ink, ~17.5:1 on `bg`)
  - `muted`: `oklch(0.742 0.023 25)` | `#b8a5a3` (warm taupe secondary ink, ~8.2:1 on `bg`)
  - `border`: `rgb(255 245 240 / 0.14)` (hairline structural rules)
  - `border-strong`: `rgb(255 245 240 / 0.28)` (active control edge, focus hover)
  - `accent`: `oklch(0.556 0.228 24)` | `#e3142b` (primary CTA fill, display numerals)
  - `accent-hot`: `oklch(0.625 0.236 24)` | `#ff3044` (CTA hover, oversized serif counters)
  - `accent-text`: `oklch(0.68 0.205 24)` | `#ff5a62` (inline links & small accent text, >= 5.5:1 on `bg`)
  - `accent-fg`: `oklch(0.985 0.004 30)` | `#fff9f8` (primary CTA label, ~4.6:1 on `#e3142b`)
  - `warn`: `oklch(0.79 0.12 72)` | `#e0ab5d` (hardware/pre-alpha disclosure rule & label)
  - `success`: `oklch(0.76 0.13 150)` | `#6ac58e` (paired with explicit `"Copied"` text label)

## Spacing, radius, shadow

- Spacing base: `8px`, modular scale: `8 / 12 / 16 / 24 / 32 / 48 / 64 / 96 / 128px`.
- Radius: strictly two values: `10px` (code/video frames, `14px 0 0 14px` flush-right edge-bleed screenshots on desktop) and `999px` (pill CTAs only).
- Shadow approach: **defined hairline edge only** (`1px solid var(--line)`). Zero drop shadows, zero glowing colored box-shadows anywhere on the page.

## Layout and composition

- Grid: full-bleed sections with a `1320px` inner editorial track for prose, film, numbers, explorer, install, and FAQ; asymmetric `minmax(280px, 34vw) 1fr` desktop grid for `#demos` where screenshots bleed flush to the right viewport edge.
- Spacing rhythm: tight (`8px–16px`) inside heading/description pairs and code toolbars; generous (`clamp(4.5rem, 9vw, 8rem)`) between major sections.
- Signature layout move: sticky `100svh` knockout hero transitioning seamlessly into the 16:9 launch film, followed by asymmetric flush-right demo bands.
- Density: airy editorial marketing page with crisp technical tables.
- Responsive: desktop-first editorial grid gracefully collapsing at `980px` and `640px` down to `390px` with zero horizontal overflow.

## Components and states

- Buttons: primary filled (`#e3142b`, `--accent-fg`), secondary hairline-outlined (`transparent`, `--line-strong`, `--fg`), subtle action (`Copy` button in code panels). States: default, hover (surface/luminance shift only, no font-weight change), active (`scale(0.985)`), focus-visible (`box-shadow: 0 0 0 2px var(--bg), 0 0 0 4px var(--accent-hot)`).
- Code & Output Explorer: `role="tablist"` horizontal hairline tabs (`overflow-x: auto` on small screens without clipping focus ring), `aria-selected`, `border-bottom` active underline in `--accent-hot`, ArrowLeft/ArrowRight/Home/End keyboard switching, live Copy confirmation with text + icon state swap.
- Tables: text left-aligned, numeric metrics right-aligned in crimson serif `tabular-nums`, single hairline row dividers, no vertical cell borders.
- Accordions (FAQ): native `<details>` / `<summary>` with accessible focus ring and pure-CSS crimson serif `+` / `–` indicator.
- Focus ring: `box-shadow: 0 0 0 2px var(--bg), 0 0 0 4px var(--accent-hot)` with `scroll-margin-top: 84px` on anchored targets.

## Motion

- Duration scale: `--dur-fast: 140ms`, `--dur-normal: 240ms`, `--dur-slow: 420ms`.
- Easing: `--ease-out: cubic-bezier(0.22, 1, 0.36, 1)`.
- What animates: `transform` and `opacity` only (plus `--p` CSS variable on the hero scroll track driving `opacity` and `transform`). Zero layout property animation, zero bounce/elastic easing, zero fade-in-up on scroll sections (content is 100% visible at rest!).
- Reduced motion: `@media (prefers-reduced-motion: reduce)` collapses `.hero` from `180svh` to `100svh`, keeps the hero wordmark at static crisp contrast without scroll-scrubbing, pauses decorative motion, and keeps all fades fast/calm.

## Iconography

- Minimal inline SVG icons only where functionally needed (copy checkmark/clipboard, external arrow, subtle scroll chevron): `16px` grid, `1.5px` stroke, round caps/joins. Zero emoji icons, zero icon-tile feature headers.

## Imagery and illustration

- Mode: 100% real rendered GPU captures from `docs/media/` copied into `site/media/` (`shader_playground.png`, `sdf_cards.png`, `mesh_or_rt.png`, `textured_cube.png`, `triangle.png`) plus `hero_bg.mp4`, `launch_film.mp4`, and `film_poster.png` supplied by `@editor`.
- Zero stock photos, zero abstract blobs, zero hand-coded SVG illustrations.
- Fallback: hero stage includes a deep crimson radial-linear ember gradient *behind* `hero_bg.mp4` strictly as a zero-flash poster/load fallback inside the knockout letters.

## Accessibility

- Skip link to `#main` visible on focus.
- Semantic landmarks (`<header>`, `<nav>`, `<main>`, `<section>`, `<footer>`, proper `h1` -> `h2` -> `h3` hierarchy).
- `aria-label` on navs and controls, `role="tablist"` / `role="tab"` / `role="tabpanel"` / `aria-controls` / `aria-selected` on Code Explorer, `aria-live="polite"` on copy feedback.
- Targets `>= 40px` height on CTAs, tabs, and FAQ summaries; `>= 28px` on utility buttons.
- WCAG AA contrast verified across body (`17.5:1`), muted (`8.2:1`), accent text (`>= 5.5:1`), and primary button (`~4.6:1`).
- Color never sole indicator (Copy changes text `"Copy"` -> `"Copied"`, active tab uses underline + `aria-selected` + foreground shift, FAQ uses `+`/`–`).

## Tokens (source of truth)

See `:root` block in [styles.css](styles.css). Adapter: plain CSS custom properties.

## Cards and surfaces

- Zero boxed SaaS cards. Hairline borders only on functional media frames (`.film-frame`, `.demo-shot`, `.explorer-panel`) and outlined buttons. Zero nesting of bordered boxes inside bordered boxes beyond subtle tab-panel internals.

## Slop audit

- Date: 2026-12-29 | Result: pass (0 tells remaining)
- Checks:
  - Color: no purple/indigo/violet, no gradient text, no neon box-shadow glow, no cream reflex. (Hero ember backdrop is strictly video fallback inside knockout letterforms.)
  - Typography: `Instrument Serif` (upright, never italic) + `IBM Plex Sans` + `JetBrains Mono`; scale ratio >= 1.25; no Inter/Roboto/Arial/system-ui; `tabular-nums` on every metric; no eyebrow pill above `h1`.
  - Layout: zero-card hairline rhythm, sticky knockout hero, asymmetric `34vw / 1fr` edge-bleeding showcase rows, real sequential `01–04` install steps only.
  - Visual detail: no side-tab accent borders on rounded cards (`.warn` is a flat unrounded editorial note with `border-left` only), no border+shadow stacking, no glassmorphism blur bloat, no pulsing dots or marquees.
  - Motion & A11y: transform/opacity only, content visible at rest (`opacity: 1`), `prefers-reduced-motion` honored, full keyboard support on Code Explorer & native `<details>` FAQ, visible focus rings.
  - Honesty: all metrics verified from `docs/benchmarks.md`; all code snippets copied/adapted verbatim from `metal/` and `examples/`.

## Changelog

- 2026-12-29: Added transparent 16-petal rosette icon (`site/media/icon.png` 256×256, `site/media/favicon.png` 64×64) wired into `<head>` and `.site-nav`; contained `#demos` screenshots inside `.wrap` with balanced left/right margins and `12px` radius on all 4 corners; framed Apple M4 / 100 Hz metrics as example measurements alongside Apple Silicon macOS 26+ adaptive ProMotion (`60–120 Hz`); phrased `.metallib` and runtime MSL compilation neutrally ("no `MetalToolchain` required").
- 2026-12-29: Initial design system, tokens, landing page, interactive code explorer, and `llms.txt` created for `bloody-metal` `v1.0.0`.
