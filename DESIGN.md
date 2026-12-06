---
name: Lievik
description: Routes what you publish to the audiences it fits, and remembers what each one already got.
colors:
  paper: "#f3f2ee"
  app-ground: "#f1f0ec"
  card: "#ffffff"
  ink: "#2d2f33"
  muted: "#77756f"
  rule: "#e4e2dc"
  route: "#5f7fa6"
  route-strong: "#4a6a91"
  route-deep: "#3d5879"
  route-tint: "#e0e7f0"
  sent: "#6a9174"
  sent-text: "#52755b"
  sent-tint: "#e1ebe3"
  pending: "#dbb862"
  pending-text: "#7a5d26"
  pending-tint: "#f5ebcc"
  clay: "#c2694f"
  clay-strong: "#a8533c"
  clay-deep: "#8a4332"
  dark-ground: "#1c1d1f"
  dark-surface: "#2c2d31"
  dark-rule: "#3e3f43"
  dark-text: "#ebe9e4"
  dark-text-secondary: "#b3b0a8"
typography:
  display:
    fontFamily: "Jost, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(44px, 4.6vw, 64px)"
    fontWeight: 700
    lineHeight: 1.02
    letterSpacing: "-0.025em"
  headline:
    fontFamily: "Jost, ui-sans-serif, system-ui, sans-serif"
    fontSize: "clamp(34px, 3.6vw, 48px)"
    fontWeight: 700
    lineHeight: 1.06
    letterSpacing: "-0.02em"
  page-title:
    fontFamily: "Jost, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.875rem"
    fontWeight: 600
    lineHeight: 1.2
    letterSpacing: "-0.02em"
  title:
    fontFamily: "Jost, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.125rem"
    fontWeight: 500
    lineHeight: 1.4
    letterSpacing: "-0.01em"
  score:
    fontFamily: "Jost, ui-sans-serif, system-ui, sans-serif"
    fontSize: "1.5rem"
    fontWeight: 600
    lineHeight: 1
    fontFeature: "tnum"
  body:
    fontFamily: "ui-sans-serif, system-ui, -apple-system, Segoe UI, Roboto, Helvetica Neue, Arial, sans-serif"
    fontSize: "0.875rem"
    fontWeight: 400
    lineHeight: 1.43
  landing-body:
    fontFamily: "Jost, ui-sans-serif, system-ui, sans-serif"
    fontSize: "18px"
    fontWeight: 400
    lineHeight: 1.55
  label:
    fontFamily: "ui-sans-serif, system-ui, sans-serif"
    fontSize: "0.75rem"
    fontWeight: 500
    lineHeight: 1.33
rounded:
  sm: "4px"
  md: "6px"
  lg: "8px"
  frame: "10px"
  full: "9999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "16px"
  row-x: "20px"
  lg: "24px"
  page-y: "32px"
components:
  button-primary:
    backgroundColor: "{colors.route-strong}"
    textColor: "{colors.card}"
    rounded: "{rounded.md}"
    padding: "8px 16px"
    typography: "{typography.label}"
  button-primary-hover:
    backgroundColor: "{colors.route-deep}"
  button-secondary:
    backgroundColor: "{colors.card}"
    textColor: "{colors.ink}"
    rounded: "{rounded.md}"
    padding: "8px 12px"
  button-cta:
    backgroundColor: "{colors.clay-strong}"
    textColor: "{colors.card}"
    rounded: "{rounded.md}"
    padding: "16px 24px"
  button-cta-hover:
    backgroundColor: "{colors.clay-deep}"
  nav-item-active:
    backgroundColor: "{colors.route-tint}"
    textColor: "{colors.route-deep}"
    rounded: "{rounded.md}"
    padding: "8px 12px"
  score-chip-high:
    backgroundColor: "{colors.route-tint}"
    textColor: "{colors.route-deep}"
    rounded: "{rounded.sm}"
    padding: "2px 8px"
    typography: "{typography.score}"
  score-chip-mid:
    backgroundColor: "{colors.rule}"
    textColor: "{colors.ink}"
    rounded: "{rounded.sm}"
    padding: "2px 8px"
  score-chip-low:
    backgroundColor: "{colors.app-ground}"
    textColor: "{colors.muted}"
    rounded: "{rounded.sm}"
    padding: "2px 8px"
  badge-sent:
    backgroundColor: "{colors.sent-tint}"
    textColor: "{colors.sent-text}"
    rounded: "{rounded.sm}"
    padding: "4px 8px"
  badge-pending:
    backgroundColor: "{colors.pending-tint}"
    textColor: "{colors.pending-text}"
    rounded: "{rounded.sm}"
    padding: "4px 8px"
  panel:
    backgroundColor: "{colors.card}"
    rounded: "{rounded.md}"
---

# Design System: Lievik

## Overview

**Creative North Star: "Soft Sutnar"**

Routing made visible, quietly. Lievik shows one relation: this post fits these audiences, and this one already got it. The world is warm paper and graphite ink with a handful of muted routing colours, each of which has exactly one job. Everything that is not doing a job stays neutral. It borrows Ladislav Sutnar's habit of making structure legible with flat colour and thin lines, softened: low contrast, no hard black, no neon.

There are two modes. **Persuade** is the landing page (`app/views/pages/landing.html.erb`): Jost throughout, a large headline, one clay call to action, and a routing figure (a post, three thin arrows, three audience bars carrying a score and a sent/not-yet state) that draws once on load. **Operate** is the signed-in app: dense, calm, system UI for body text, Jost only for headings and numerals, route blue for every working action. Light and dark are both first-class; dark is soft graphite, never pure black.

The views are written in stock Tailwind colour names. Instead of renaming classes, `app/assets/stylesheets/application.tailwind.css` redefines the scales inside `@theme`, so the class names are aliases for the world's colours.

**Pending follow-up (requested by the owner):** the native Android app (`android/`, Compose, Material 3) has not adopted this world yet. When it does, map the same palette onto Material colour roles (paper/graphite surfaces, route blue as primary, clay as error), use Jost for display and score numerals, and keep the same colour jobs and score treatment.

**Key Characteristics:**
- Warm paper ground, graphite ink, hairline rules; flat surfaces.
- Four muted routing colours, one job each: route blue, sage, ochre, clay.
- Jost for display, headings and score numerals; system UI for dense app text.
- Scores are big tabular numerals with no % sign.
- Shadows are 1px lifts, never glows.

## Colors

Soft, warm and low-contrast: muted hues on paper, each reserved for a job.

### Primary
- **Slate Route Blue** (`route`, `route-strong`, `route-deep`, `route-tint`): links, text selection, focus rings, the active nav item, high-fit scores, and the app's primary buttons (`route-strong` at rest, `route-deep` on hover). In views this is `purple-*`, `blue-*` and `indigo-*`, which all resolve to the same scale.

### Secondary
- **Sage** (`sent`, `sent-text`, `sent-tint`): sent, published, success. Views write it as `green-*` / `emerald-*`.
- **Ochre** (`pending`, `pending-text`, `pending-tint`): not sent yet, waiting, draft, warnings. Views write it as `yellow-*` / `amber-*`.

### Tertiary
- **Clay** (`clay`, `clay-strong`, `clay-deep`): the landing page's one primary action ("Start 3 free days"), the landing headline's single accented word, the wordmark arrow, errors, and destructive actions on hover. Views write it as `red-*` / `orange-*` / `rose-*` / `pink-*`.

### Neutral
- **Warm Paper** (`paper`): page ground on the landing, body ground in the base layer, `theme-color` and manifest colour in light mode.
- **App Ground** (`app-ground`, `gray-100`): the signed-in body ground.
- **Card White** (`card`): panels, lists, the post card.
- **Graphite Ink** (`ink`): body text.
- **Muted Stone** (`muted`, `gray-500`): secondary text and meta lines. In dark mode an override lifts `gray-500/600` text to `gray-400` for contrast.
- **Hairline** (`rule`, `gray-200`): borders and dividers.
- **Soft Graphite** (`dark-ground`, `dark-surface`, `dark-rule`, `dark-text`, `dark-text-secondary`): the dark theme; `dark-ground` is the dark `theme-color`.

### Named Rules
**The Aliased Scale Rule.** `purple-*` in a view is route blue, on purpose. Do not "fix" it, and do not add hues outside the remapped scales (gray, purple/blue/indigo, green/emerald, yellow/amber, red/orange/rose/pink). Arbitrary hex values in views are off-system.

**The One Job Rule.** Sage means sent, ochre means not sent yet, clay means the landing's primary action or an error/danger, route blue means you can go or act here. A fill never borrows a status colour for decoration.

**The Quiet Operate Rule.** App primary buttons are route blue, not clay. Clay on every working screen was too loud; it stays reserved for the landing CTA and danger. Sign out is muted grey and turns clay only on hover.

## Typography

**Display Font:** Jost (self-hosted variable woff2, weights 400-700, latin + latin-ext, in `app/assets/fonts/`), falling back to the system sans.
**Body Font:** system UI stack in the app; Jost on the landing.

**Character:** Jost's geometric shapes carry the voice (headings, the wordmark, numerals); the system face keeps dense working text fast and familiar.

### Hierarchy
- **Display** (`display`): landing hero headline only, `text-wrap: balance`.
- **Headline** (`headline`): landing section headings.
- **Page title** (`page-title`): app `h1`, `text-3xl font-semibold` (`text-2xl sm:text-3xl` where the title is a user-supplied name). `h1`-`h3` get Jost and negative tracking from the base layer automatically.
- **Title** (`title`): app section headings, `text-lg font-medium`.
- **Score** (`score`): Jost 600 with tabular numerals (`font-display tabular`); 24px in audience rows, 16px in score chips, 44px in the landing bars.
- **Body** (`body`): app text, `text-sm`.
- **Label** (`label`): meta, badges and button text, `text-xs`/`text-sm font-medium`, sentence case.

### Named Rules
**The Numeral Rule.** Scores and counts are Jost tabular numerals with no % sign. Strong numbers are ink; zero counts recede to `gray-300` / `dark:gray-600`.

## Layout

The app shell is a fixed 256px left sidebar (`lg:pl-64`) on desktop and a translucent fixed top bar below `lg`. Page content sits in `px-4 py-8 sm:px-6 lg:px-8` with `space-y-6` between blocks. Page headers are `flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between`: they stack below `sm`, and action groups `flex-wrap`. Meta rows (counts, filters, bylines) always `flex-wrap`. Lists are divided rows inside one bordered panel (`divide-y`, rows `px-5 py-4`), not grids of cards.

The landing uses a 1200px shell (`min(1200px, 100% - 48px)`), a two-column hero (copy left, routing figure right), sections separated by a hairline top border and 104px padding, and ruled columns (top rule in ink, column dividers in hairline) for install and pricing.

## Elevation & Depth

Flat. Depth comes from tonal layers (paper, app ground, card white; graphite, surface, elevated in dark) and hairline borders. The stylesheet redefines `shadow-sm` and `shadow` as 1px lifts; in dark mode both collapse to a single 1px dark line.

### Shadow Vocabulary
- **Lift** (`shadow-sm`: `0 1px 0 rgb(45 47 51 / 0.06), 0 1px 2px rgb(45 47 51 / 0.05)`): buttons and inputs.
- **Lift, panel** (`shadow`: `0 1px 0 rgb(45 47 51 / 0.07), 0 2px 6px -2px rgb(45 47 51 / 0.08)`): rare raised panels.

### Named Rules
**The 1px Lift Rule.** Shadows are 1px lifts only, never glows or decoration. Use `shadow-sm` or `shadow`; do not reach for `shadow-lg`/`shadow-xl`, which the theme does not remap.

## Shapes

Gently rounded and flat. Buttons, inputs, panels and nav items use 6px (`rounded-md`); small chips and badges 4px (`rounded`); the landing's post card and bars 8px, screenshot frames 10px. Circles are for avatars and the landing's step numbers. Borders are 1px hairlines. The only line art is the thin routing arrow (wordmark, landing figure, app icon), used where something actually routes.

## Components

### Buttons
- **Shape:** 6px radius (`rounded-md`), `text-sm font-medium`, `px-4 py-2`.
- **Primary (app):** route blue, `bg-purple-600 hover:bg-purple-700 text-white shadow-sm`.
- **Secondary (app):** white with a `gray-300` hairline and ink text, `hover:bg-gray-50`; dark `bg-gray-800 border-gray-600`.
- **Call to action (landing only):** clay, 16px 24px, 18px Jost 600, white text (graphite text in dark), arrow glyph drawn as inline SVG.
- **Danger:** neutral at rest, clay on hover (sign out: `text-gray-500 hover:text-red-600`).
- **Focus:** global 2px route-blue outline, 2px offset.

### Chips
- **Score chip** (`relevance_score_class` in `app/helpers/application_helper.rb`): 80-100 route-blue tint, 50-79 neutral (`gray-200`/ink), below 50 muted (`gray-100`/`gray-500`). Fit, not alarm: never red or green.
- **Status badges:** sage tint for sent/published, ochre tint for draft/not sent; `px-2 py-1 text-xs font-medium rounded`.
- **Language tag:** `text-[11px]` uppercase code on `gray-100`, 4px radius.

### Cards / Containers
- **Corner Style:** 6px.
- **Background:** card white (`dark:bg-gray-800`).
- **Border:** 1px `gray-200` (`dark:border-gray-700/70`).
- **Shadow Strategy:** none at rest (see Elevation).
- **Internal Padding:** rows `px-5 py-4`, section headers `px-4 py-5 sm:px-6`. Informational panels (active jobs) may sit on a route-blue tint (`bg-purple-50`).

### Inputs / Fields
- **Style:** `rounded-md`, `gray-300` hairline, `shadow-sm`; dark inputs sit on `gray-900` with a `gray-700` border (forced by the stylesheet).
- **Focus:** route-blue border and ring (`focus:border-purple-500 focus:ring-purple-500`); caret is route blue.

### Navigation
- Sidebar on `gray-50` / `dark:gray-950` with a hairline right border; wordmark at the top.
- Items: `rounded-md px-3 py-2`, 20px stroke icons; active is route-blue tint (`bg-purple-100/80 text-purple-800`, dark `bg-purple-950 text-purple-200`), inactive ink with a grey hover.
- Below `lg`: fixed translucent top bar (`bg-gray-50/95 backdrop-blur`) with a slide-in menu.

### Audience list (signature)
`app/views/channels/_audience_list.html.erb`, shared by dashboard and channels index. One row per audience: name, language tag, then a meta line that is sage ("last sent …") or ochre ("never sent"), and on the right the waiting count as a 24px Jost tabular numeral. The whole row is a link; hover turns the name route blue.

### Wordmark (signature)
`app/views/layouts/_wordmark.html.erb`: "Lievik" in Jost bold with a thin clay routing arrow. The app icon (`public/icon.svg`) is the same idea: a graphite node routed to three bars in sage, ochre and stone.

### Routing figure (landing signature)
A white post card, three thin arrows (the weakest dashed and faded), three 88px audience bars with tinted fills (sage = sent, ochre = not sent yet, neutral = below threshold) and 44px Jost scores. Under `prefers-reduced-motion: no-preference` the arrows draw (900ms, `cubic-bezier(.16,1,.3,1)`) and the bars settle in staggered; otherwise the end state shows. Hovering a bar thickens its route in route blue.

## Do's and Don'ts

### Do:
- **Do** write colours with the existing Tailwind names: `purple-*` for route blue, `green-*` for sent, `yellow-*` for not sent / waiting, `red-*` for errors and danger, `gray-*` for everything else.
- **Do** make app primary buttons route blue (`bg-purple-600 hover:bg-purple-700`), and keep clay for the landing CTA and danger.
- **Do** show scores as Jost tabular numerals (`font-display tabular`) with no % sign, styled by `relevance_score_class`.
- **Do** stack page headers below `sm` (`flex-col sm:flex-row`) and let meta and action rows `flex-wrap`.
- **Do** design light and dark together; use the theme colours `#f3f2ee` (light) and `#1c1d1f` (dark) in meta tags and the manifest.
- **Do** gate any motion on `prefers-reduced-motion` and show the end state without it.

### Don't:
- **Don't** introduce hues outside the remapped scales, or arbitrary hex values in views.
- **Don't** use eyebrow or kicker labels above headings.
- **Don't** use side-stripe borders (`border-l-4` accents) on cards, rows or alerts.
- **Don't** use decorative shadows; `shadow-lg`/`shadow-xl` and glows are off-system.
- **Don't** fill a surface with sage, ochre or clay unless it states sent, waiting or error.
- **Don't** add gradients, neon, or card grids of features.
