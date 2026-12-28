# Voice Pipes website

The marketing site for [voicepipes.app](https://voicepipes.app): [Astro](https://astro.build), pre-rendered to plain
HTML and CSS, served by Cloudflare Workers static assets.

**Status: live at [voicepipes.app](https://voicepipes.app)** (home, `/setup`, `/docs` and `/blog`). The home page is the "Home · voicepipes" artboard
of the Voice Pipes Website design (a Claude design canvas), built on the Voice Pipes design system (its Philosophy,
Sundown tokens, components and logo rules) with the system's own logo and mascot files. `/setup` covers installation and permissions first. Keep the optional key links used by the app (`/setup#openrouter` and `/setup#jev`).
`/docs` is the developer docs (terminal install, the `vp` reference, config.toml, reading aloud, agents) and `/blog` the blog, both
written in Markdown (see Writing below). The other pages in the sitemap aren't designed yet.

This folder is independent of the Mac app: `build.sh`, `Package.swift` and the release workflow never read it, and a
website change is not an app release (no `VERSION` bump or release notes).

## Commands

Node 22.12 or later.

```sh
npm ci               # install exactly what package-lock.json pins
npm run dev          # dev server on http://localhost:4321
npm run check        # astro check: TypeScript and Astro diagnostics
npm run build        # → dist/
npm run payload      # what each page downloads (raw, gzip, brotli); fails if a page's client JS passes 3 kB
npm run verify       # check + build + payload + install and link checks
npm run preview      # build, then serve dist/ with Wrangler's local Cloudflare runtime (production routing,
                     # 404 page and _headers) on http://localhost:8787
```

## Layout

| Path | What |
| --- | --- |
| `src/pages/` | One file per URL. `features/speed.astro` builds to `features/speed.html`, served at `/features/speed` |
| `src/components/` | The home page's sections, in page order from `SiteHeader` to `SiteFooter`; `HeroDemo` is the illustrative demo |
| `src/pages/privacy.astro` | What this website measures (Cloudflare Web Analytics) and doesn't, apart from the app's privacy (`/#local`) |
| `src/pages/setup.astro` | The first launch, permissions, local defaults and optional cloud connections |
| `src/content/docs/` | The developer docs, one Markdown file per page; `src/pages/docs/[...slug].astro` renders them with the sidebar |
| `src/content/blog/` | Blog posts, one Markdown file each; `src/pages/blog/` has the index, the post page and `rss.xml`; `FlowFigures.astro` steps a post's animated figures |
| `src/content.config.ts` | The two collections and their front matter |
| `src/layouts/Base.astro` | The document shell: title, description, canonical URL, `noindex`, fonts, skip link |
| `src/styles/global.css` | All styles: the design system's colour tokens, the design's classes and its two breakpoints (900 and 520 px), plus the header's own (720 and 360 px) |
| `src/lib/releases.ts` | Reads the newest releases from the app's `RELEASE_NOTES.md` for the Changelog section |
| `src/assets/brand/` | The site's one-colour mark, its 16 px favicon drawing and the Wrangler (its README says where each comes from); `src/lib/svg.ts` draws them at whole-pixel sizes |
| `src/pages/favicon.svg.ts` | Serves the mark's 16 px drawing as `/favicon.svg` |
| `src/site.ts` | Download URL, agent prompt and copyable installer command |
| `public/` | Static files including `install.md`, `llms.txt`, `_headers` and `_redirects` |
| `scripts/payload.mjs` | The payload report behind `npm run payload` |
| `wrangler.jsonc` | Cloudflare hosting: the asset directory, 404 handling and the custom domain |

## Writing docs and posts

- **A blog post** is a Markdown file in `src/content/blog/`; its file name is its URL (`my-post.md` → `/blog/my-post`).
  Front matter: `title`, `description` (the index and the feed use it) and `date` (`2026-10-02`); `draft: true`
  keeps it out of the build. The index, the post page and `/blog/rss.xml` pick it up.
- **A docs page** is a Markdown file in `src/content/docs/` (`index.md` is `/docs`). Front matter: `title`, `nav` (its
  sidebar name), `description`, `order` (its place in the sidebar) and optionally `headline` (the big lowercase
  heading; the title, lowercased, by default). `##` headings become the sidebar's sections, `###` their subsections.
- **Figures** in a post are plain HTML in the Markdown file, using the `fig__*` classes in `global.css` (see
  `why-i-built-voice-pipes.md`; keep each figure free of blank lines). In `<figure data-flow>`, elements with
  `data-step="n"` appear one stage at a time (`FlowFigures.astro`); without JavaScript or with reduced motion
  everything shows at once. A figure that changes state from stage to stage (the read-along card in
  `read-it-to-me.md`) carries `data-stage` set to its finished stage, and its parts list the stages they belong to
  (`data-on`, `data-cur`, `data-done`, `data-ul`, `data-hov`, `data-lit`; `FlowFigures.astro` documents each). Those
  styles live in `FlowFigures.astro`, so only blog posts load them. Label recreations of the app as illustrative,
  not screenshots.
- Code blocks are plain (no highlighter). Fence commands as `sh` and they get a Copy button; fence sample output as
  `text` and they don't.
- Docs describe the app as shipped: check commands against the CLI source (`Sources/VoiceTools/CLI/`) and
  `Tools/install.sh`, and say which version a page matches. Link the docs pages rather than files in the source repository.

## Installation links

`/` and `/setup` expose the agent prompt and a link to `/install.md` even without JavaScript. Keep that guide
as plain Markdown with a successful response. `/install` still goes to the human-readable guide. The
[redirects](https://developers.cloudflare.com/workers/static-assets/redirects/) in `public/_redirects` route
`/install.sh` to the same GitHub release as the signed DMG. Keep the single canonical script in
`../Tools/install.sh`. The release pipeline publishes it. `public/llms.txt` lists the direct agent guide.

After changing installation, run `npm run verify` and check the copy buttons and both links on desktop and
mobile. Confirm a plain-text fetch of the homepage exposes `/install.md` and the shell snippet in that file
parses in macOS Bash and zsh. Test the Mac build separately with `python3 Tools/check_setup.py` from the root.

## Content that comes from the app

- **Changelog** lists the newest four entries of `RELEASE_NOTES.md` at the repository root, summarised by each
  bullet's bold lead, so it is current after every release. The build reads `../RELEASE_NOTES.md`, so it needs the
  whole repository (as Workers Builds checks it out), not `website/` alone.
- Figures and models on the page come from measurements and the app's code (`Stats.astro` and `Routing.astro`
  name their sources).

## Where it differs from the design

- **Header (owner's request, 2026-10-02):** the design's six section links made the bar crowded, and below 1100 px
  they were hidden, Setup with them. Now one nav, the same on every page and screen: **Product** (a disclosure listing
  the home page's Tracks, Building blocks, Routing, On your Mac and Changelog), **Setup**, **Docs** and **Blog**, then
  **Download**. Product is a `<details>`, so it works without JavaScript; a small script closes it on Escape, a click
  elsewhere or a picked link. The current page (or the docs or blog page you're under) is bone, underlined in rose.
  Below 720 px the nav takes its own row under the lockup and Download; every target is 44 px tall.
- **Changelog rows** come from the release notes (above), so the text differs from the design's 1.1.0-era sample.
- **Logo (owner's request, 2026-10-02):** the full-colour Sundown mark was hard to read at header size, so the site
  uses the one-colour version: the `›` prompt, three pipes with their slits and the base pipe, from the logo canvas's
  one-colour glyph, in bone on the violet band at 36 px (2 × its 18 px grid). The wordmark is 20 px (18 below 720 px,
  16 below 360), tracked at -0.02em, the `|` in rose. The favicon is the same drawing redrawn for 16 px, on a violet
  tile so it reads on light and dark tabs. The Sundown mark stays the app icon.
- **Fonts** are served from this site instead of Google Fonts; **a skip link** and **pink focus rings** on every link
  (the design system's focus style) are added for keyboard use.
- **Animated hero (owner's request, 2026-10-02):** a saguaro, the Wrangler in boots and spurs playing his harmonica,
  notes drifting up, and an illustrative demo of five takes (dictation, terminal, email, read aloud, ask) staged as
  capture, processing, done, with clearly labelled made-up timings. Pause, replay and a take picker; it holds still
  with reduced motion and pauses when the hero is off-screen or the tab is hidden.
- **Headlines in Ultra**, a readable western slab (the owner found Silkscreen hard to read large); Silkscreen stays as
  the accent on the small feature titles. Cowboy copy around takes ("brand your words", "no steer left behind").
- **The Wrangler in boots and spurs** in the hero and closing call to action. No booted singing pose exists yet, so
  both use the busking pose.
- **Copy matched to the app.** Four starters ship with the app. Local Fast dictation and Read aloud are
  enabled on new installs. The two cloud shortcuts start off. The first hero example is local dictation.
- **Contrast:** text the design set in the "comment" colour (timestamps, block notes, footer note, 3.2–3.7:1) uses
  `--fg-muted` instead, as the design system's own note on that token asks; it stays on the `›` marks.

## Keeping it fast

- **Almost no client JavaScript:** the hero demo's sequencer (about 2 kB), the docs' Copy buttons, the blog
  figures' stepper and the header's Product menu (closing it; it opens without JavaScript), all inline. `npm run payload` holds each page to 3 kB and fails on any script from another host, which it can't
  measure. Cloudflare's Web Analytics beacon (below) is the one exception: Cloudflare injects it on voicepipes.app, so
  it's never in `dist/`. It's about 30 kB (10 kB gzip), loaded separately, and the payload report prints it apart. Everything else is CSS: the notes, the Wrangler's bob and the cursor are stepped CSS animations, still
  under reduced motion, and the demo shows a finished take without JavaScript.
- **CSS inlined** in each page (`build.inlineStylesheets: 'always'`) and the illustrations are inline SVG, so a page
  loads its HTML, fonts and any local screenshots. The setup screenshot below the fold loads lazily.
- **Fonts served from this site**, not a font CDN: Astro's Fonts API copies the latin JetBrains Mono (variable, every
  weight in one file), Ultra and Silkscreen files from the installed Fontsource packages, preloads JetBrains Mono and Ultra, and adds
  size-matched fallbacks so text doesn't jump when they arrive.
- Files under `/_astro/` are fingerprinted and cached for a year (`public/_headers`); HTML revalidates with an ETag
  on every visit, so a deploy shows up immediately.
- No adapter and no Worker script: Cloudflare serves the files directly, and static asset requests are free and
  unmetered.

## Hosting

Cloudflare's current Astro guide deploys a fully static site as Workers static assets with no adapter, so that is
the setup here (`wrangler.jsonc`):

| | |
| --- | --- |
| Worker | `voice-pipes-website` (no script, assets only) |
| Custom domain | `voicepipes.app`. Deploying attaches it, and Cloudflare creates the DNS record and certificate |
| Zone | `voicepipes.app` is the production hostname on Cloudflare |
| Account | Use the account that holds the `voicepipes.app` zone. The project leaves `account_id` unset. |
| workers.dev | Production isn't (`workers_dev: false`); Previews are, at `<preview>-voice-pipes-website.<subdomain>.workers.dev` with `X-Robots-Tag: noindex` |

To publish an approved version:

1. From `website/`, run `npm ci && npm run verify`, then `npx wrangler deploy --dry-run`. The homepage reads
   the repository’s release notes, so publish an app release first when the changelog includes that release.
2. Use `npx wrangler login` or a scoped `CLOUDFLARE_API_TOKEN` for the account that owns `voicepipes.app`.
3. `npx wrangler deploy` publishes `dist/` to the existing Worker. The tagged app release does not run this step.
4. Verify the homepage changelog, `/docs/menu-bar`, `/llms.txt`, the `/install` redirect, the 404 page and
   the latest signed download.

If this machine uses the separate Cloudflare CLI (`cf`) login, `cf auth login --device --no-browser` allows
approval on another machine. Use `cf zones list --name voicepipes.app` to select the owning account and
`cf workers deployments list --script-name voice-pipes-website` to check the existing Worker. To publish
assets alone with this login, use a separate static build directory with the same Worker settings as
`wrangler.jsonc`. Check `cf workers versions create ./dist --dry-run`, compare the resulting assets with
`dist/` and verify the domain, routing and 404 settings. Upload with `cf workers versions create --prebuilt`
and deploy that version to the existing Worker with `cf workers deployments create`. This leaves the triggers
and DNS in place. The two CLIs use separate login profiles.

Optional hosting changes:

- **www.voicepipes.app.** A Custom Domain only answers its exact hostname, so `www` needs a proxied DNS record and a
  redirect rule to the apex in the zone
  ([Cloudflare's guide](https://developers.cloudflare.com/workers/configuration/routing/custom-domains/)).
- **Automatic deploys** (optional). Workers Builds can build and deploy on push: connect this repository in the
  Cloudflare dashboard with root directory `website`, build command `npm run build` and deploy command
  `npx wrangler deploy`.

## Analytics

The site has no tracking code of its own. **Cloudflare Web Analytics** is on for the `voicepipes.app` zone, with automatic setup **excluding visitor data in the EU**. Cloudflare turned it on when the zone was
added (2026-10-02). For visitors outside the EU, Cloudflare injects its beacon into each HTML page and reports to
`voicepipes.app/cdn-cgi/rum`. EU visitors get no beacon. `/privacy` describes this to visitors. **Change that page
whenever this setting changes.**

- **Where to look:** Cloudflare dashboard → **Web Analytics** → `voicepipes.app`. **Manage site**
  holds the setting.
- **What it gives:** visits, page views, path, referrer host, country, browser, OS, device type, page load time and
  Core Web Vitals. Bots can be excluded. The dashboard keeps six months, and data older than 7 days is sampled.
  ([Cloudflare's docs](https://developers.cloudflare.com/web-analytics/data-metrics/))
- **What it doesn't:**
  - custom events, so there are no download clicks or copies of the install command;
  - query strings or UTM tags;
  - EU visitors;
  - visitors whose ad blocker blocks `static.cloudflareinsights.com`;
  - installs or use of the app.
- **Previews aren't measured.** Their `workers.dev` hosts aren't in the zone, so nothing is injected there.
  Production's `workers.dev` host is off.
- **Changing it** (a privacy change, so update `/privacy` in the same release):
  - Including EU visitors, or switching to a hand-installed snippet, is a **Manage site** option.
  - A snippet in `Base.astro` would also need the payload check's external-script rule lifted for that one host.

### Downloads

Download buttons and the installer fetch files from GitHub Releases (`brancusi/voice-tools-releases`), so the website
redirects `/install.sh` and GitHub serves the files. GitHub’s per-file `download_count` is the downloads baseline:

```sh
gh api repos/brancusi/voice-tools-releases/releases --paginate \
  --jq '.[] | .tag_name as $t | .assets[] | "\($t)\t\(.name)\t\(.download_count)"'
```

Read it with care:

- Counts are per release and cumulative, so sum across releases.
- `Voice-Pipes.dmg` counts the buttons and `curl … install.sh | bash`, since the installer fetches the DMG too.
- `install.sh` counts terminal installs. The versioned zip and `appcast.xml` are mostly Sparkle update checks and
  updates from installed apps, not new users.
- Bots, mirrors, retries and links shared elsewhere count too. A download isn't an install, and nothing here measures
  use.

## Previews

[Worker Previews](https://developers.cloudflare.com/workers/previews/) publish a build to its own public `workers.dev`
URL without touching production: Previews never take over routes or custom domains, and `voicepipes.app` is marked
`previews_enabled: false`. With the same login as above, from `website/`:

```sh
npm ci && npm run verify
npx wrangler preview --name pr-<number> --tag "$(git rev-parse --short HEAD)"   # needs Wrangler 4.135+ (the pinned one)
```

It prints the Preview URL (always the latest deployment of that Preview) and a deployment URL for that exact build.
`npx wrangler preview delete --name pr-<number>` removes a Preview and its deployments. Noindex keeps it out of search
results; it doesn't make it private.
