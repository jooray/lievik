---
version: 1
slug: "app-views-pages-landing-html-erb"
primary_target: "app/views/pages/landing.html.erb"
related_targets: ["app/views/layouts/application.html.erb","app/views/layouts/_navigation.html.erb"]
---

# Surface brief: Lievik landing + web app shell (redesign)

Scope: landing page `/`, `/en|sk|cs|es` (Persuade) and the whole signed-in web app shell (Operate: navigation, dashboard, channels, channel events, sources, events, editor pages, settings). Both light and dark first-class. The native Android app (Compose, Material 3) follows this world afterwards through Material color roles and type scale: same palette, same score treatment, same calm.

Audience and job: creators with several audiences who return after weeks away; desktop sit-down sessions and phone triage. Landing must convert hosted visitors into a 3-day trial (Nostr sign-in, then 15,000 sats / 30 days) without inventing proof. Proof on hand: real app screens (synthetic, labeled demo data), open source + self-host + Android via Zapstore/Obtainium/GitHub, MCP, and the author's own story as a creator in general (not only courses).

User steer (binding): functional first; minimal; soft, pleasant colors, not high contrast; no analog-world metaphors and no decorative features that would disturb work. Rejected: the purple/orange incumbent, startup-SaaS card grids and gradients, crypto/cyberpunk neon, decoration inside the app. Sister project Emanator (signal-routing console) may be echoed in spirit, not copied.

## Direction contract

THESIS: Routing made visible, quietly. Lievik's one idea is "this post fits these audiences, and this one already got it"; the surface shows that relation directly (a post routed into soft audience bars carrying a score and a sent/not-sent state) and refuses the category default of a headline over a screenshot over a row of feature cards.

OWN-WORLD: Soft Sutnar. Warm paper ground (#f3f2ee) and graphite ink (#2d2f33); muted routing colors used only for jobs: slate blue (#5b7fa6) for routes and links, ochre (#e0c06e) for not-yet-sent, sage (#8fae9a) for sent/success, clay (#c4705a) for the one primary action and errors. Dark: soft graphite ground (#1c1d1f), never pure black. Flat color bars with 6px radius, hairline rules, no shadows beyond a 1px lift, thin arrows only where something actually routes. Jost for display and score numerals; system UI stack for dense app body text. Score numerals are big and tabular; everything else is quiet.

STORY: A visitor understands in one viewport that Lievik scores what they publish for each audience and remembers what each one already got; believes it because they see a real post routed with real-looking scores and sent state, and later the actual app screens; acts by starting a 3-day trial with Nostr sign-in. In the app, the returning user sees per audience what is new since they last wrote and acts on it.

FIRST VIEWPORT: Landing at 1440x900: slim nav (wordmark with arrow, How it works, Pricing, Android, language, Open Lievik). Left column ~500px: headline at ~68px Jost bold with one word in clay, two-sentence lede, clay "Start 3 free days" button and a fine-print line with price. Right: one post card (white, small byline) with three thin arrows into three soft audience bars (blue tint "sent 12 Nov 94", ochre tint "not sent yet 81", neutral "below threshold 47"); the third arrow faded. Signature interaction: the routing animates once on load (arrows draw, bars fill, scores count) and hovering a bar highlights its route; reduced motion shows the end state.

FORM: chosen pick card "Soft Sutnar" (position 1 on the grounded list of round 2, chosen by the user over the rolled assignment); seed:aad756374b64eabe

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
