# rede — website

Marketing + docs site for **rede**, the native macOS menu bar dictation/rewrite app.
Bilingual (DE/EN), dark "voice-first / electric" design mirroring `../DESIGN.md`.

Built with **Next.js 16 (App Router)** + **Tailwind v4**, exported as a fully static site.
German is the default locale.

## Develop

```bash
pnpm install --frozen-lockfile
pnpm dev          # http://localhost:3000/rede/ (basePath is /rede)
pnpm lint
pnpm build        # static export → out/
```

CI uses Node 22 and pnpm 9. A newer local Node major also builds the site (the final copy update was
linted and exported with Node 26 and pnpm 9); the lockfile is not touched. `next build` writes the
finished site to `out/`; there is no Node server in production, so `pnpm start` is not part of the
workflow.

To check the export the way GitHub Pages serves it, expose `out/` under the `/rede` prefix:

```bash
mkdir -p /tmp/rede-preview && ln -sfn "$PWD/out" /tmp/rede-preview/rede
python3 -m http.server 3000 -d /tmp/rede-preview   # http://localhost:3000/rede/
```

## Structure

```
src/
  app/
    [locale]/            # de | en — root layout lives here (html/body)
      page.tsx           # landing one-pager (hero, modes, how, privacy, shots, download)
      docs/              # docs area with sidebar (setup, hotkeys, openai/context/memory, local)
      datenschutz/       # privacy policy
      impressum/         # imprint (PLACEHOLDER — fill before launch)
    globals.css          # rede design tokens (Ink / Violet / Lime, mode accents)
  components/            # all UI sections + shared primitives
  i18n/dictionaries.ts   # all DE/EN copy (de = typed source of truth)
  lib/site.ts            # download / github / appcast URLs, locales
public/
  index.html             # root redirect → de/ (static hosts have no Accept-Language proxy)
  .nojekyll              # serve the _next/ folder as-is on Pages
  brand/rede-mark.svg    # reused from the app icon source
  screenshots/           # app screenshots (captured from an earlier build of the app)
  icon.png / icon-1024   # favicon + OG image
```

## Content and release status

All copy lives in `src/i18n/dictionaries.ts`; `de` is the typed source of truth and `en` mirrors it.
The docs pages are fixed routes (`setup`, `hotkeys`, `openai`, `local`) that render `blocks` from the
dictionary, so new topics go into those pages' blocks without a layout change. The `openai` page now
also carries the context, memory and Apple Mail topics (nav label "OpenAI, kontext & memory").

The site describes the current source, which goes beyond the public download (1.1.0, build 2, signed
with a local identity, not notarized). Two strings say so and must be updated or removed when the
follow-up release ships: `download.note` and `docs.pages.index.intro`. The root `README.md` carries
the same status note. No version or date is hard-coded in `src/lib/site.ts`; the download button stays
on the latest-release page.

The copy states one provider contract and every page has to agree with it: online (OpenAI) or
secure local is an exclusive global choice. Online sends all speech, live text and rewriting to
OpenAI; secure local keeps all of it on the Mac and sends none to OpenAI. Local speech engines (Whisper,
Apple Speech, Moonshine) and local live text are described as local-path-only, OpenAI live text and
automatik as online-path-only, and saved settings for the unused side as kept but inert. Fallbacks stay
on the chosen side. When touching the `modes`, `privacy`, `docs.pages.setup`, `openai` or `local`
blocks or `legal.privacy`, keep both locales in step with that contract.

Screenshots are labelled as coming from an earlier version and must stay
labelled until they are replaced with current, sanitized captures (then update the `DIMS` map in
`components/screenshots.tsx` and both `docs/screenshots/` and `public/screenshots/`).

## Locales

Routing is `/[locale]/...` with `de` and `en`. The site is static, so there is no
`Accept-Language` redirect: `public/index.html` sends the project root to `de/`, and
visitors switch language in the header. Add a locale: extend `locales` in `src/lib/site.ts`
and add the matching object in `src/i18n/dictionaries.ts`.

## Deployment

The site is published as a **GitHub Pages project site** at `https://aslomon.github.io/rede/`.
`next.config.ts` sets `output: "export"`, `basePath: "/rede"` (also used as asset prefix),
`trailingSlash: true` and unoptimized images, so every route becomes a `folder/index.html`
that Pages serves directly.

`.github/workflows/deploy-web.yml` builds and deploys it: it runs on pushes to `main` that
touch `web/**` or the workflow file (and on manual dispatch), installs with
`pnpm install --frozen-lockfile`, runs `pnpm build`, uploads `web/out` and publishes it with
`actions/deploy-pages`. README-only changes do not trigger a site deploy.

### Sparkle auto-update feed

The feed is **not** hosted on Pages. The app's `Info.plist` points `SUFeedURL` at
`https://github.com/aslomon/rede/releases/latest/download/appcast.xml`, and each release
publishes `rede-<version>.zip`, `release.json` and `appcast.xml` together. See
`../docs/release-process.md`. Do not copy the feed into `public/`.

`src/lib/site.ts` keeps the download button on the latest-release page, because the `.zip`
asset name carries the version.

## Design

This site implements `../DESIGN.md`. Brand rules: wordmark `rede.` always lowercase
with a lime accent dot; dark-first; Acid Lime only on dark surfaces; German UI copy is
lowercase rede-voice. Run design work through the `frontend-design` skill and keep it
consistent with `../DESIGN.md`.
