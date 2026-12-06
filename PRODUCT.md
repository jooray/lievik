# Product

<!-- impeccable:product-schema 1 -->

## Platform

adaptive

One product, two front ends: the Rails web app (desktop and installable PWA) and a native Kotlin/Compose Android app (`android/`) that talks to the same server through `/api/v1`. The web stays the reference implementation, and the Android app follows Material 3 on its own hardware.

## Users

**Primary: the author.** A Nostr creator who publishes across Nostr and the web and keeps in touch with several distinct audiences on a low-frequency cadence. Lievik is his own tool first.

**Secondary: other creators, hosted or self-hosted.** The app is open source, and the hosted instance at `lievik.cypherpunk.today` sells paid access. Turning a hosted visitor into someone who starts a trial and then pays is now a real goal. The landing page and the first-run path have to earn that. Daily speed for someone who already knows the domain still matters as much as before; conversion must not cost the returning user anything.

The job, in the user's own words: *"I'm about to write to one specific audience. What have I made since I last wrote to them, what is relevant to them, and what did I already send?"*

**Two real usage scenes, both first-class:**
- **Desktop, sit-down sessions.** Reviewing scored events, selecting material, building and editing a newsletter in markdown.
- **Phone: the native Android app, or the installed PWA.** Reviewing the incoming feed, marking things used, quick capture of a manual item. The Android app has full parity with the web through `/api/v1`; the PWA covers every other phone.

Neither is a degraded version of the other.

## Product Purpose

Lievik remembers what content matters to which audience, and what has already been sent to whom.

It ingests content (the user's own Nostr posts, accounts they follow, RSS feeds), scores each item 0–100 for each channel against a relevance prompt the user wrote, tracks per-channel usage, and helps draft the outgoing message from the selected pieces.

Success: when it is time to write to a channel, the right material surfaces without the user having to remember it exists, and nothing gets repeated to an audience that already saw it.

## Positioning

Two things a neighboring tool could not truthfully copy:

- **Per-audience memory across long gaps.** Curation tools optimize for high-frequency publishing. Lievik is built for channels contacted monthly or yearly, where the hard problem is recall, not throughput.
- **The creator's own output is an ingested source, not just a reading feed.** Source `distance` (0 = the user's own content) is a first-class ranking input.

What it is not: a scheduler, a social-media manager, an analytics product.

## Operating Context

- **Channels are audiences.** A course's students, a meetup newsletter, a project's Signal group. Each carries a free-text relevance prompt written in markdown and a score threshold.
- **Sources are Nostr npubs and RSS feeds**, each with a `distance` 0–10 baseline that shapes ranking.
- **The rhythm is bursty.** Long dormant stretches, then one concentrated session when it is time to write. The app is often opened after weeks away, with a backlog waiting.
- **Authentication is Nostr-only.** NIP-07 browser extension or NIP-46 remote signer (Amber). No passwords, no email, no account recovery flow.
- **Agents are a real client.** An MCP server at `POST /mcp` with token auth exposes the same data to AI agents and scripts.
- **Paid access on the hosted instance.** Prepaid in sats through the shared nostr-billing service: 15,000 sats per 30 days, a free 3-day trial that starts on the first real action (adding or refreshing a source, rating, AI), and an all-access bundle shared with sister projects. Browsing, configuring and manual entry stay free; ingestion, rating and AI need a trial or paid time. No subscription to cancel. Self-hosted installs run with billing off.
- **Four interface languages:** English, Slovak, Czech, Spanish.
- Runs at `lievik.cypherpunk.today`; source at `github.com/jooray/lievik`; the Android app ships through GitHub releases, Zapstore and Obtainium.

## Capabilities and Constraints

**Shipped:** source management with background ingestion (Nostr + RSS); AI relevance scoring per channel; unified dashboard feed; per-channel event browsing with used/unused filtering; manual event entry; content builder with streaming generation, refinement and version history; RAG chat over the user's own content; AI-assisted channel creation; activity log with job progress; API tokens and MCP tools; installable PWA; native Android app with sync; paid access with trial; UI in en/sk/cs/es; two rating engines (chat model, or the Venice decision model) selectable per user.

**Technical constraints that bind design:**
- Rails 8.1 with Hotwire (Turbo + Stimulus), Tailwind 4, esbuild. Server-rendered; no SPA framework is coming.
- Android: Kotlin + Jetpack Compose, Material 3. `docs/API_V1.md` is the contract between the two front ends, and they must not drift apart in behavior.
- SQLite in development, MariaDB 10.11 in production. Portability limits apply to JSON expressions and long text columns.
- The PWA must never run a stale build. Version polling with automatic reload is mandatory, not optional.
- CSP with nonces. Inline `onclick`/`oninput` handlers do not run; interaction goes through Stimulus.
- The markdown editor is a separate bundle and must stay out of `application.js`.
- Ingested content and AI output are both untrusted. Prompt injection is a standing condition.

**Terminology direction (decided, not yet built):** the interface should move toward plain language — "account", "feed", "post" — and surface Nostr identifiers (npub, relay, kind, nevent, NIP-46) only where they are technically required. The current UI uses raw protocol vocabulary throughout. That is incumbent implementation, not an endorsed choice.

## Brand Commitments

**None are binding, and a fresh redesign is wanted.** The name "Lievik", the purple `#6d4bc3`, the icon and the landing page's warm-canvas world are all incumbent implementation. The user has explicitly left the entire identity open to replacement, including the name.

**The current purple / orange look is rejected.** In the user's words it "looks like AI slop". Treat it as an anti-reference: evidence of what to move away from, not something to polish.

**Sister project: Emanator** (`~/projects/nostr-emanator`, a Nostr post scheduler by the same author, with its own PRODUCT.md and DESIGN.md). Lievik gets its own visual language, but a recognizable family relation between the two is welcome.

Two things future work still owes:

- **Dark mode is first-class.** Every surface is designed and verified in both themes. Light-first with a dark afterthought is a failure, not a tradeoff.
- **The current state is drifted, not plural.** The landing page runs a purple / warm-canvas world; the app shell runs a gray / amber Tailwind world with `!important` overrides layered over Tailwind's own greys. Treat that as one inconsistency to resolve, not as two valid systems to preserve.

## Evidence on Hand

**Real, usable material:** `README.md` (product narrative, including the course-creator scenario written out in full), `SPECIFICATION.md` (architecture and feature spec), `docs/API.md` and `docs/lievik-mcp-skill.md` (MCP reference), the existing landing page copy, a live production deployment, and public source on GitHub.

**Real pricing:** 15,000 sats / 30 days, 3-day free trial, prepaid with no subscription (`config/locales/billing/`). Quote these from the billing config, never from memory.

**Absent — future work must not invent these:** no testimonials, no named customers or logos, no user counts, no case studies, no press coverage. There is no public user base to cite. The landing page makes no such claims today; it stays that way. (The rating-engine benchmark in `AGENTS.md` is internal engineering evidence, not marketing material.)

## Product Principles

1. **Memory, not throughput.** The job is recalling what fits whom and what was already sent. Speed of publishing is somebody else's problem.
2. **Two scenes, one product.** Desktop builds, phone reviews. Design for both or the phone half quietly rots.
3. **The user's own work sits at the center.** Followed sources feed it; they do not outrank it.
4. **AI proposes, the user decides.** Every score, draft and proposal stays reviewable, editable and reversible.
5. **Plain language on the surface, protocol underneath.** Nostr detail appears where it is needed to finish a task, not as the default vocabulary.
6. **Free to look, paid to work, honest about which is which.** A visitor can sign in, see and configure everything before paying; what needs a trial is stated plainly at the point it is needed, never sprung as a surprise.

## Accessibility & Inclusion

- **The interface ships in English, Slovak, Czech and Spanish.** No layouts that depend on English string lengths, no text baked into images, room for strings that grow 30–40% longer. Slovak and Czech use the formal "vy"; Spanish uses "tú".
- **Dark mode parity is a requirement**, restated here because it is a usage-condition issue as much as a visual one — this app gets opened at night.
- No formal conformance level (e.g. a WCAG target) has been set. Nothing in the product establishes one yet; do not assume one silently.
