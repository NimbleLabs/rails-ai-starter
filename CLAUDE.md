# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## How work happens here: NimbleHQ

Apps made from this starter are run with NimbleHQ (https://pilot.nimblehq.com). Harris approves tasks there, and
NimbleHQ's builder agent builds each one unattended, start to finish. Harris also works in these repos directly
with Claude Code. The same rules apply to both.

- **One task, one small change.** Build what the task asks and nothing more.
- **main is production.** Every change goes: a branch, `bin/rails quality` passes, merge to main,
  `git push origin main`, `git push dokku main`, then check that `https://<APP_HOST>/up` answers 200.
- **Deploying is part of finishing,** not a separate step to ask about. Never leave merged work undeployed. No
  pull requests, staging servers or long-lived branches. With no `dokku` git remote (the starter itself, or an
  app that hasn't launched yet) there is nothing to deploy: stop after pushing to origin.
- **Migrations run on every deploy** (`app.json`), against live data. Make them safe for it: add columns and
  tables rather than renaming or dropping them in the same deploy, and never lose data.
- **If a deploy fails,** try one fix. If it still fails, revert the merge, push and deploy the revert, then say
  what went wrong.
- **Server settings are Harris's.** NimbleHQ sets up the server once, at launch. After that the only server
  command to run is the deploy: no `dokku config:set`, and never touch production data. If a change needs a new
  environment variable, API key or domain, stop and say exactly what to set.
- **What's new** comes from NimbleHQ, so don't edit it here (see "Production").
- Write everything users read in plain language: short sentences, no jargon.

## Claude Code permissions

`.claude/settings.json` is committed so every app starts with the same permissions: the commands in "How work happens here" run without a prompt, and force-pushes, destroying apps or databases on the server, and reading secrets are refused. Add narrow rules like `Bash(bin/rails test*)`, because broad ones can be suspended in auto mode. Personal rules go in `.claude/settings.local.json`, which is not committed.

## Tech Stack

- **Backend**: Rails 8.1.1 with PostgreSQL
- **Frontend**: React 19 with Vite, served via vite_rails. **React is the standard for
  every SPA in this app — do not add Vue, Svelte or another framework.**
- **Styling**: Tailwind CSS 4.x, CSS-first config. Design tokens and the shared
  component classes live in `app/assets/tailwind/application.css` — see "Design system".
- **Authentication**: Devise, plus "Sign in with Google" (omniauth-google-oauth2)
- **MCP server**: `/mcp`, built on the official `mcp` gem, with Doorkeeper as its OAuth 2.1 server.
  See "MCP server".
- **Bot protection**: reCAPTCHA Enterprise (`recaptcha` gem)
- **LLM Integration**: ruby_llm gem (~> 2.0), Claude (Anthropic) by default, OpenAI available
- **Email**: bootstrap-email, ahoy_email (tracking), mailkick (unsubscribe management)
- **Analytics/Metrics**: Ahoy (`ahoy_matey`) — the one and only analytics tool here. See "Analytics (Ahoy)".
- **Error tracking**: our own `Log` model. No Rollbar, no Sentry. See "Error logging (internal Logs)".
- **Background Jobs**: Solid Queue (Rails 8 default)
- **Caching**: Solid Cache
- **Action Cable**: Solid Cable
- **Rich Text**: Action Text with Trix editor
- **File Storage**: Active Storage
- **URL Slugs**: FriendlyId
- **Testing**: Minitest, Capybara system tests (headless Chrome), SimpleCov coverage. `bin/rails quality` is
  the gate for every change. See "Testing and quality".

## Testing and quality

Apps built on this starter are written mostly by AI agents, so the test suite is how anyone, human or agent,
knows the app works. **Great test coverage is a requirement here, not a follow-up.** Tests are part of every
change: write them as you build, not after.

> **The rule: a change is not finished until `bin/rails quality` passes and the `quality/report.json` it
> writes is committed with that change.**

`bin/rails quality` runs every test, system tests included, with coverage, then RuboCop and Brakeman, and
writes `quality/report.json`. It exits non-zero, and you must fix the cause, when:

- any test fails or errors, **or is skipped**;
- line coverage is below `QualityReport::MINIMUM_LINE_COVERAGE`;
- line coverage falls more than `QualityReport::MAX_COVERAGE_DROP` points below the last committed report;
- RuboCop finds an offense, or Brakeman finds a warning or is out of date (`bundle update brakeman`).

**How production knows.** Tests never run in production. The report is committed with the code it tested and
deploys with it, and the admin's **Quality** page (`/admin/quality`, `QualityReport`) shows it: the checks,
coverage by area and by file, failing tests, and a history built from earlier committed reports. The report
also records a fingerprint of every source file. If the running code differs from what the suite tested, the
page says **Out of date** and lists the files. So run `bin/rails quality` **after your last code edit**, and
again after a merge or rebase.

### What every change needs

- **A model, service or job**: unit tests for its behavior, including the unhappy paths: invalid input, nil
  and empty values, the boundary of every limit, and a third-party call failing.
- **An endpoint**: integration tests for success, signed out (401), wrong role (403), invalid input (422), and
  the JSON shape the React apps and the mobile app depend on. The API is the contract; test it like one.
- **A React page or flow**: a system test that it mounts and does its main job. Add it to the every-page lists
  in `test/system/admin_spa_test.rb` and `test/system/admin_mobile_test.rb`, which also check it fits a phone.
- **A bug fix**: a test that fails without the fix and passes with it.
- Test behavior through public interfaces, one behavior per test, named for that behavior
  (`"a skipped test fails the report"`, not `"test_skips"`).

### Never

- **Never skip, delete or loosen a test to get to green.** A skipped test counts as a failure. Fix the code. If
  the test itself is wrong, fix it and say why in the commit message.
- **Never lower a threshold** in `QualityReport`, and never exclude files from coverage, to make a run pass.
  When coverage climbs, raise `MINIMUM_LINE_COVERAGE` to just below it.
- **Never write a test that runs code without checking what it did.** Coverage measures what ran, not what
  was verified. A test without meaningful assertions games the number and protects nothing.
- **Never let a test touch the network.** Stub the outside world (Faraday's test adapter as in
  `test/controllers/whats_new_test.rb`, `Object#stub`, `Minitest::Mock`). A test that needs a real API key
  will end up skipped.
- **Never hand-edit `quality/report.json`.** On a merge conflict in it, take either side and rerun
  `bin/rails quality`.

### Finding what to test

```bash
bin/rails quality                             # the whole gate; prints each check
open coverage/index.html                      # line-by-line coverage from the last run
bundle exec simplecov uncovered --missing     # least-covered files, with the exact uncovered lines
```

The Quality page's "Least-covered files" table shows the same thing in production. Start with the 0% files.

## Production: one database and a real health check

- Production uses **one database** (`DATABASE_URL`). Solid Queue, Solid Cache and Solid Cable tables are ordinary
  migrations in `db/schema.rb`, so `bin/rails db:migrate` alone sets up a new server; a Dokku-linked Postgres is
  enough. `app.json` runs that migration on every Dokku deploy.
- `/up` (`HealthController`) checks the database, pending migrations, required tables and a cache round-trip,
  and returns 503 naming what's broken. Add a product's own core tables to `REQUIRED_TABLES` as it grows.
- Production mail goes through SendGrid when `SENDGRID_API_KEY` is set; `APP_HOST` sets the domain in email links.
- **What's new** (`/whats-new`, `WhatsNewFeed`) lists what users can do, newest first, from NimbleHQ's feed
  (`WHATS_NEW_FEED_URL`). NimbleHQ's builder adds an entry whenever it ships something users will notice, so don't
  edit the list here. The page is cached and keeps its last good copy, so it never depends on NimbleHQ being up.
- **Admins:** `bin/rails admin:invite EMAIL=...` makes that person an admin (creating the account if needed) and
  emails them a link to set their password (it lasts 6 hours; after that, "Forgot your password?"). NimbleHQ runs
  it for the project's creator on launch. Safe to rerun.
  - **With `ADMIN_PASSWORD`** (at least 12 characters) it sends no email, and a new account gets that password. An
    existing account keeps its own, so a rerun never resets anyone's password. Pass it to that one command,
    `dokku run --env ADMIN_PASSWORD=... <app> bin/rails admin:invite EMAIL=...`, never with `config:set`: a
    config var is stored on the server and shown by `config:show`. Use a different password for each app.
- `config/vite.json` builds dev and test assets into `public/vite-dev` and `public/vite-test`. Never point
  `publicOutputDir` at `public/` itself: Vite empties its output folder first, which deletes the error pages and
  favicons.
- **Images are made at development time and committed, never drawn or converted on the server.** Apps deploy to
  Dokku with buildpacks, so libvips and other native image tools aren't something production can count on. Nothing in the app needs libvips at runtime today (`bin/rails brand:images`
  runs on your machine). Active Storage variants (`.variant`, resized uploads) would change that, so check the
  server's buildpack before adding one.

## Development Commands

### Setup
```bash
bin/setup              # Install dependencies, prepare DB, start server
bin/setup --skip-server # Setup without starting server
```

### Running the Application
```bash
bin/dev                # Start all services (Rails, Vite, Tailwind CSS)
bin/rails server       # Rails server only (port 3000)
bin/vite dev           # Vite dev server only
```

### Database
```bash
bin/rails db:prepare   # Create/migrate/seed database
bin/rails db:migrate   # Run pending migrations
bin/rails db:test:prepare # Prepare test database
```

### Testing
```bash
bin/rails quality                 # The gate: every test + coverage + RuboCop + Brakeman → quality/report.json
bin/rails test                    # Run all tests except system tests
bin/rails test:system             # Run system tests only
bin/rails test test/models/user_test.rb  # Run single test file
bin/rails test test/models/log_test.rb   # Internal logging system
npx vite build                           # Type-free build check for the React apps
```

### Code Quality
```bash
bin/rubocop           # Run linter (omakase style)
bin/rubocop -a        # Auto-fix linter issues
bin/brakeman          # Security vulnerability scan
bin/importmap audit   # JavaScript security scan
bin/rails annotaterb:annotate # Update model schema annotations
```

## Architecture

### Two React Applications

The project has **two React 19 SPAs**, both mounted on a `#app` div by a bare Rails
view and both sharing one component kit:

1. **User App** (`/app/*`)
   - Entrypoint: `app/javascript/entrypoints/application.jsx`
   - Root: `app/javascript/app/UserApp.jsx` (react-router, `basename="/app"`)
   - Host page: `app/views/static/app.html.erb`
   - Deliberately minimal — the starting point for a real product UI.

2. **Admin App** (`/admin/*`)
   - Entrypoint: `app/javascript/entrypoints/admin.jsx`
   - Root: `app/javascript/admin/AdminApp.jsx` (react-router, `basename="/admin"`)
   - Host page: `app/views/static/admin.html.erb`
   - Layout: `app/javascript/admin/layout/` — permanent sidebar at `lg+`, off-canvas
     drawer below it. Nav items are data in `layout/navItems.js`.
   - Pages: `app/javascript/admin/pages/` — dashboard, users, contacts, email
     templates, articles, logs, quality, theme.

Both host pages serialize the signed-in user into `window.__currentUser`, so the SPAs
boot without a round trip. Rails catch-all routes (`get "admin/*other"`) make deep
links and refreshes work.

### Shared frontend building blocks

Import with the `~` alias (= `app/javascript`).

- **`~/lib/api`** — `api.get/post/put/patch/delete`, plus `resource(basePath)` and
  `toFormData(model, attrs)` for multipart. Sends the CSRF token, never blindly
  `JSON.parse`s a response, and throws `ApiError` (which exposes `.fieldErrors` and
  `.messages` from the Rails error envelope).
- **`~/lib/hooks`** — `useResource` (load + loading/error, aborts on unmount),
  `useMutation` (pending/error around a save), `useFlash`, `useTitle`.
- **`~/components/ui`** — `Page`, `PageHeader`, `Card`, `DataTable`, `Button`, `Badge`,
  `Field`, `Toolbar`, `DetailList`, `Pagination`, `ConfirmModal`, `Alert`/`ErrorAlert`,
  `StatTile`, `EmptyState`, `Spinner`.
- **`~/components/TrixEditor`** — Action Text rich-text editing. Attachments are
  disabled (there is no upload endpoint in this app).

**`DataTable` is how every list is built.** It renders a real `<table>` at `md+` and
**stacked cards below `md`** — a table is unusable on a phone. Because of that, columns
are declared as data (`{ key, header, primary, render, wide }`) rather than hand-written
`<td>`s. Mark exactly one column `primary`; it becomes the card heading on mobile.

### Mobile

Every React screen must work on a phone: no fixed pixel widths, no horizontal page
scroll, tap targets at least 40px, grids that start at one column, form action rows
that stack (`flex-col-reverse sm:flex-row`), and long values that `truncate` or
`break-words`. Use `DataTable` rather than a bare `<table>`.

### Rails Routes Structure

- Static pages: Root `/`, About, Privacy, Terms
- Devise auth: `/sign-in`, `/register`, `/logout`
- Resources: `/articles`, `/contacts`, `/email-templates`, `/logs`, `/log-subscriptions`
  (the last two are JSON-only, consumed by the React admin)
- API: `/api/v1/users/*`, `/api/v1/sessions`, `/api/v1/registrations` (JSON format)
- Mobile ingestion: `POST /api/v1/logs` (errors), `POST /api/v1/events` (Ahoy analytics)
- MCP: `/mcp`, `/oauth/authorize` (consent page), `/oauth/token`, `/oauth/revoke`, `/oauth/register`,
  `/.well-known/oauth-protected-resource(/mcp)`, `/.well-known/oauth-authorization-server`
- Ahoy JS/native endpoints: `/ahoy/visits`, `/ahoy/events`
- Admin dashboard metrics: `GET /dashboard/metrics.json?days=N`
- Test suite report card: `GET /quality.json` (reads the committed `quality/report.json`)
- Theme: `GET /theme.json`, `POST /theme/preview.json`, `PUT /theme.json` (development only; writes `config/app.yml`)
- React SPAs: `/app/*` and `/admin/*` (catch-all routes to the respective apps)

### Key Models

**User**
- Uses Devise for authentication, optionally via Google (`provider`, `uid`, `avatar_url`)
- FriendlyId slugs based on name
- Has `role` enum (user: 0, admin: 1)
- Mailkick subscriptions (`has_subscriptions`)
- After create: sends welcome email, subscribes to newsletter

**Article**
- FriendlyId slugs based on title
- Action Text rich content (`has_rich_text :content`)
- Active Storage featured image (`has_one_attached :featured_image`)
- Fields: title, description, author, category, published, featured, published_at

**Contact**
- FriendlyId slugs based on name
- Mailkick subscriptions
- Email validation with URI::MailTo::EMAIL_REGEXP
- Tracks Ahoy messages for email campaign tracking
- After create: subscribes to newsletter

**Log**
- The internal exception/error log — this app's replacement for Rollbar
- `level` enum (info/warn/error/fatal), `source` (web/job/mobile/console/app)
- Repeats of the same problem roll up into one row (`occurrences`, `last_seen_at`) via a `fingerprint`
- `resolved_at` for triage; admin UI at `/admin/logs`
- See "Error logging (internal Logs)" before writing anything that touches it

**LogSubscription**
- A notification rule: channel (email/slack), destination, `min_level`, `throttle_minutes`
- Managed in the admin at `/admin/log-notifications`

**Chat/Message System** (ruby_llm 2.0)
- `Chat` (`acts_as_chat`, belongs to a user, optional title) and `Message` (`acts_as_message`, with attachments)
- Models, tool calls, usage (tokens and cost) and batches live in RubyLLM's own `ruby_llm_*` tables; there are
  no app `Model`/`ToolCall` classes anymore
- A chat needs its model in `ruby_llm_models`: `bin/rails ruby_llm:load_models` fills it from the gem (offline,
  repeatable) and runs on every Dokku deploy via `app.json`

### Email Architecture

**Template System**
- `EmailTemplate` model with `has_rich_text :content` for HTML emails
- `SendEmailTemplateJob` for bulk sending to contacts
- Bootstrap-email for responsive email styling
- Ahoy Email for open/click tracking
- Mailkick for unsubscribe management

**User Journey**
- Welcome email sent 2 seconds after user creation
- Auto-subscribe to "Newsletter" on signup
- Contacts track "first outreach email" with custom queries

### Environment Configuration

Required environment variables (use .env in development via dotenv-rails):
- `OPENAI_API_KEY` - for ruby_llm OpenAI integration
- `ANTHROPIC_API_KEY` - for ruby_llm Anthropic integration
- `DATABASE_URL` - PostgreSQL connection (auto-configured in database.yml)
- `SLACK_WEBHOOK_URL` - incoming webhook for `SlackService` system alerts (optional)
- `MAIL_FROM` - from address for every email, Devise's password resets included (`ApplicationMailer.from_address`).
  Blank means `Harris Reynolds <harris@nimblelabs.com>`, which SendGrid has verified; SendGrid refuses any
  address it hasn't, and the request that sent the mail fails
- `SENDGRID_API_KEY` - production mail goes through SendGrid when set; without it, production mail isn't delivered
- `APP_HOST` - the app's domain, used for links in emails and as the MCP server's URL (production; in
  development only for a tunnel, see "MCP server")
- `SOLID_QUEUE_IN_PUMA` - `true` runs background jobs (welcome emails, log alerts) inside the web process; set it on a single-process Dokku app, or jobs never run
- `NIMBLEHQ_METRICS_TOKEN` - shared with NimbleHQ, which reads one day of traffic a night from `GET /api/metrics/daily`; unset hides the endpoint
- `WHATS_NEW_FEED_URL` - NimbleHQ's public feed for this product; shows `/whats-new` and its footer link (unset hides both)
- `CORS_ORIGINS` - comma-separated allowed origins for `/api/v1/*` and `/ahoy/*`
- `RECAPTCHA_SITE_KEY`, `RECAPTCHA_ENTERPRISE_API_KEY`, `RECAPTCHA_ENTERPRISE_PROJECT_ID` -
  bot protection; all three unset disables it (see "Bot protection")
- `GOOGLE_CLIENT_ID`, `GOOGLE_CLIENT_SECRET` - "Sign in with Google"; unset disables it

### Deployment

- Dokku: `git push dokku main` builds and deploys, and `app.json` runs the migrations first. That is the whole
  release; see "How work happens here".
- NimbleHQ's launcher sets up each app's server, and Dokku builds the app with buildpacks. There is no
  `Dockerfile`: the server has what the buildpacks install and nothing more, so anything native the app needs at
  runtime has to come from a buildpack.
- CI via GitHub Actions: brakeman, importmap audit, rubocop, tests


## Design system

The look is shared deliberately with `mobile-app-starter` (and with FitnessHQ,
which it was ported from) so both halves of a project read as one product: warm
neutrals, soft surfaces, low-opacity shadows, and a brand that each app sets in
one place.

### The app's name and look: `config/app.yml`

**`config/app.yml` (read by `AppConfig`) is the one place an app's name, tagline,
initials and look are set.** The look is five choices: a heading font and a body
font from the approved list (`AppConfig::FONTS`, Google Fonts that also ship as
Expo packages), a primary and a secondary color, and a corner style (sharp,
soft, round). Everything else is derived in `AppConfig::Theme`: hover and
dark-mode shades, white or dark text on the primary, a tinted panel color, the
radii. The primary must read on white at 3:1; the file is checked at boot and by
`test/models/app_config_test.rb`, so a bad one never ships.

- **Every page shell renders `shared/_theme_head`** after application.css: the
  Google Fonts link and a `<style>` overriding the brand `--theme-*` variables.
  Server-side, so there's no flash of the default look.
- **Never hard-code the name or initials.** In views use `app_config.name` and
  `brand_mark(size_classes)`; in React, `app` from `~/lib/app` (the host pages
  put it on `window.__app`); in mailers, `app_config` (and
  `app_config.theme.primary` for inline email styles).
- **The icons and the link-preview card are files in `public/`:** `favicon.svg`,
  `favicon.png` (180x180, also the iPhone home-screen icon) and `og-image.png`
  (1200x630, a PNG because link previews don't accept SVG). **The starter's are
  placeholders that say "Starter".** Every app must regenerate them from its own
  `config/app.yml` with `bin/rails brand:images` (`BrandArtwork`; needs libvips on
  your machine, `brew install vips`) and commit them, or replace them with designed
  files of the same names and sizes. Rerun it whenever the name, tagline or look
  changes. `shared/_social_meta` writes the Open Graph and Twitter tags; a page sets
  `content_for(:title)`, `:description` and `:og_image` (an absolute URL) to share
  as itself, as articles do.
- **Change the look on the admin's Theme page (`/admin/theme`):** presets from
  `lib/themes/*-theme.json` (Nimble Labs Theme Builder exports, via
  `ThemePreset`), fonts, colors, corners and identity, with a live light and dark
  preview. Saving works in development and writes `config/app.yml` for you to
  commit; production previews only (and offers the YAML to copy). Then run
  `bin/rails brand:images` so the icons and link-preview card match.
- **The mobile app gets the same look from `bin/sync-mobile-theme`**, which writes
  `mobile-app-starter/src/constants/branding.ts` (`MobileBranding`) and installs
  the right `@expo-google-fonts` packages. `bin/new-app` runs it with the
  `--display-font`, `--body-font`, `--primary`, `--secondary`, `--corners`,
  `--short-name` and `--tagline` options; rerun it after changing the theme.
- **Adding a font:** add it to `AppConfig::FONTS` with the weights (400–800) that
  both Google Fonts and its `@expo-google-fonts` package have.

### Tokens and classes

**All tokens live in `app/assets/tailwind/application.css`** (Tailwind 4 is
CSS-first — there is no `tailwind.config.js`). The `--theme-*` custom properties
are the runtime layer: the values there are the starter's defaults, overridden
from `config/app.yml` as above, and `.dark` redefines them for dark mode.
`@theme` bridges them to Tailwind utilities (`bg-primary`, `text-on-primary`,
`font-display`, `rounded-card`, `rounded-control` for buttons, `rounded-field`
for inputs and alerts). Tailwind resolves those aliases once at the page root, so
overriding a `--theme-*` variable on an inner element changes nothing beneath it;
the Theme page's preview re-declares the aliases to work around that.

Use the semantic classes, never literal palette utilities:

| Instead of | Use |
| --- | --- |
| `bg-white`, `bg-gray-50` | `bg-surface`, `bg-surface-muted`, `bg-canvas` |
| `text-gray-900`, `text-gray-500` | `text-ink`, `text-ink-muted` |
| `border-gray-200` | `border-line` |
| `bg-purple-600` | `bg-primary` (hover `bg-primary-hover`), tints `bg-primary/10` |
| `text-white` on a primary fill | `text-on-primary` (dark text when the primary is too light for white) |
| `rounded-xl`, `rounded-2xl` on cards, buttons, inputs | `rounded-card`, `rounded-control`, `rounded-field` |

Component classes: `.btn-primary` `.btn-secondary` `.btn-outline` `.btn-danger`
`.btn-ghost` (+ `.btn-sm` `.btn-lg`), `.card` `.card-flush` `.panel-muted`,
`.stat-tile`/`.stat-label`/`.stat-value`, `.admin-table` `.table-link`
`.empty-state`, `.form-label` `.input-form-field` `.form-hint` `.form-checkbox`,
`.badge-brand|gray|green|red|amber|blue`, `.alert-info|success|warning|error`,
`.page-header` `.page-title` `.page-subtitle` `.section-title` `.eyebrow`,
`.nav-link`/`.nav-link-active`, `.brand-mark`.

Rules: no hex colors in `.erb` or `.jsx` files; add a token here rather than a
one-off utility; `.btn`, `.badge` and `.alert` are `@utility` (not `@layer
components`) precisely so the variants can `@apply` them — Tailwind 4 cannot
`@apply` a plain component class. Rebuild with `bin/rails tailwindcss:build`
(`bin/dev` watches).

## Analytics (Ahoy)

The admin dashboard at `/admin` is built entirely on Ahoy: `DashboardMetrics`
(`app/services/dashboard_metrics.rb`) turns `ahoy_visits` / `ahoy_events` into visit
counts, a dense per-day series, what people did (every event except page views, in
plain words), top pages and referrers, device split and recent sign-ups, served by `GET /dashboard/metrics.json?days=N`. That page is the argument for
keeping analytics in our own Postgres: it is one request, plain SQL, and it joins
straight against `users`.


**Ahoy is the analytics and metrics tool for this app. Do not add a third-party
analytics SDK** (Google Analytics as a product-metrics source, Segment, Mixpanel,
Amplitude, PostHog, Heap, …). Events are `Ahoy::Event` rows in our own Postgres,
which means event counts join directly against `users`, `articles`
and everything else with plain SQL, cost nothing per event, and never leave our
database.

Everything is already wired:

- `config/initializers/ahoy.rb` — `Ahoy.api = true` (so `/ahoy/visits` and
  `/ahoy/events` are mounted for ahoy.js and for native clients),
  `visit_duration = 30.minutes`, and an `Ahoy::Store` that stamps `user_id` onto
  visits/events and stops ahoy's bot filter from discarding native-app traffic.
- `app/services/analytics.rb` — the helper you should actually call.
- Web pages load ahoy.js from the marketing layout and call `ahoy.trackView()`.
- Mobile posts to `POST /api/v1/events` (`Api::V1::EventsController`).

### What NimbleHQ reads

`TrafficReport` (served by `GET /api/metrics/daily?date=`, bearer `NIMBLEHQ_METRICS_TOKEN`) is the one definition of
"how is this product doing": visitors are people whose browser sent a page view (crawlers and scripts don't),
admins never count, and outside visitors arrived from another site. Keep ahoy.js `trackView()` on every public
page, or those pages stop counting.

- **`Ahoy::Visit.by_people` is that definition,** and the admin dashboard uses it too. The server starts a visit
  for every page load, so `ahoy_visits` is mostly bots and scanners (on the first app launched from this starter,
  1,187 of its first 1,191 rows). Never count raw `Ahoy::Visit` rows as traffic.
- **The ahoy cookies must not be httponly** (`config/initializers/ahoy.rb`). ahoy.js reads them to send each page
  view against the server's visit. Until 2026-11-30 the starter made them httponly, so every browser's page views
  landed on one shared visit whose token is the string `"null"`, and apps made before then still do. Tokenless
  page views are now dropped rather than shared.

### Tracking an event

```ruby
Analytics.track(Analytics::SIGN_UP, user: user, controller: self)
Analytics.track("article_read", user: current_user, controller: self,
                properties: { slug: @article.slug })
```

`Analytics.track` never raises outside the test environment — analytics must not
be able to break a sign-up.

### Rules

1. **Track server-side, at the point the thing actually happened.** A dropped
   request, a crash on the way out, or an ad-blocker cannot deflate a number
   recorded in the controller/model that did the work — and a client cannot
   inflate it.
2. **The client may only report what the server genuinely cannot see** (e.g. a
   push notification being opened). Those names must be added to
   `Analytics::CLIENT_REPORTABLE`; `POST /api/v1/events` silently drops anything
   else, on purpose, so an event recorded on both sides can't double-count.
3. **Name events as past-tense facts** (`sign_up`, `challenge_started`), declare
   them as constants in `Analytics`, and keep `properties` small and scalar. Give
   each one a plain-English label in `Analytics::LABELS` ("Started a challenge"):
   that is what the dashboard shows, and a test fails without it.
4. Mobile sends `Ahoy-Visitor` / `Ahoy-Visit` headers on every API request
   (`mobile-app-starter/src/lib/visit.ts`) so anonymous activity stitches to the
   user as soon as they sign in. Don't break that by tracking without the
   request.

## Error logging (internal Logs)

**We do not use Rollbar or any hosted error tracker.** Exceptions go into our own
`Log` model, visible in the admin at `/admin/logs`, with notification rules at
`/admin/log-notifications`.

The whole point of this system is that it stays *readable*. Rollbar was abandoned
precisely because it logged so much noise that nobody looked at it. A log nobody
reads is worse than no log at all, because it feels like monitoring while
silently failing to be monitoring.

### The rule for all future development

> **Post to the internal Logs system surgically. Every row must be something a
> human would want to be interrupted about. If a human wouldn't act on it, it
> does not belong in Logs.**

This means:

- **DO NOT** add `Log.record` / `Rails.error.report` calls "for visibility",
  for tracing, for progress, or inside a loop that runs per-record.
- **DO NOT** log expected, handled outcomes: validation failures, a 401 from an
  expired token, a 404, a user cancelling something, an empty result set, a
  retryable network blip that the retry then fixed.
- **DO NOT** log the same failure at several layers as it bubbles up. Log it once,
  at the layer that actually knows it's a problem.
- **DO** use `Rails.logger.info/debug` for anything you merely want to see in
  the server log. That is what it is for.
- **DO** use Ahoy for anything you want to *count*. A metric is not an error.

### What already reports itself — don't duplicate it

`LogErrorSubscriber` (wired in `config/initializers/error_reporting.rb`) is
subscribed to Rails' own error reporter, so these are captured with **no code
from you**:

- unhandled exceptions from web requests (500s only — Rails' `rescue_responses`
  means `RecordNotFound`, `ParameterMissing`, `InvalidAuthenticityToken`,
  `RoutingError` etc. never arrive, and `LogErrorSubscriber::IGNORED` blocks them
  a second time even if something reports one explicitly);
- Active Job failures, but only once retries are exhausted or the job is
  discarded — a job that fails and then succeeds on retry is not an incident;
- anything passed to `Rails.error.report`.

So: **do not wrap a controller action or a job in `begin/rescue` just to log it.**
It is already covered, and doing so usually makes the report worse by discarding
the original backtrace.

### When to write an explicit call

Only where the failure is genuinely invisible to the machinery above *and* a
human needs to act. The shape to use:

```ruby
# A third-party call we swallowed on purpose, but that means a customer
# silently didn't get something.
rescue Stripe::APIError => e
  Log.error(e, source: "web", context: { user_id: user.id, invoice_id: invoice.id })
  # ...degrade gracefully...
end

# A "this should be impossible" branch.
Log.warn("Subscription active with no plan", source: "job",
         context: { subscription_id: subscription.id })
```

`Log.record` (and its `Log.info/warn/error/fatal` shorthands) never raises — not
even on `SystemStackError` — and never propagates. Context is coerced to JSON
primitives with depth/size caps, so passing it an arbitrary object is safe.

### Deduplication

Same-fingerprint failures inside `Log::DEDUPE_WINDOW` (24h) roll up into one row
with an `occurrences` counter rather than creating new rows. The fingerprint is
`error class + message with numbers/UUIDs/hex normalized out + first app frame`,
so `id=42` and `id=43` are one problem, and the row survives line-number drift.
This is a safety net, not a licence to log in a loop.

### Notifications

`LogSubscription` rows decide who hears about a log. Each has a channel (email
via `LogMailer`, or Slack via an incoming webhook), a `min_level`, and a
`throttle_minutes` gap so a recurring error re-notifies at most that often.
`LogNotificationJob` fans a log out on create and on roll-up; resolving one never
notifies. A failing channel is logged to `Rails.logger` and never re-reported,
so a broken webhook cannot cause a notification loop.

Set `SLACK_WEBHOOK_URL` (system alerts via `SlackService`) and `MAIL_FROM` in
`.env`; the app name in subjects comes from `config/app.yml`. **Email notifications need outgoing mail configured**: in
production, set `SENDGRID_API_KEY` (and `APP_HOST`); see `config/environments/production.rb`.

### Mobile

`POST /api/v1/logs` (`Api::V1::LogsController`) accepts reports from the Expo
app, authenticated or not (a crash before sign-in still matters). The client
(`mobile-app-starter/src/lib/logger.ts`) applies the same policy on its side and
dedupes locally. A client cannot forge a server-side `source`.

## MCP server

The app is an MCP server at `/mcp`, so Claude, ChatGPT, Cursor and other AI apps can use its tools as a
signed-in user. It ships with one tool, `hello`, which greets you and names the connected account.

**Adding a tool** is the usual job here:

1. Copy `app/mcp/hello_tool.rb` to `app/mcp/<name>_tool.rb`. Subclass `ApplicationTool`, set `tool_name`,
   `description` (written for the AI: say what it does and when to use it), `input_schema` and
   `annotations`, and implement `self.call(server_context:, **arguments)`.
2. Add the class to `McpServer::TOOLS`.
3. Act as `current_user(server_context)`, the user who approved the connection, and scope every query to
   what that user may see. A tool is an API endpoint: never trust its arguments to name whose data to touch.
4. Return `MCP::Tool::Response.new([{ type: "text", text: "..." }])`. For a problem the user can fix
   (bad input, not found), return `MCP::Tool::Response.new([...], error: true)` with a plain sentence.
5. Test it like `test/mcp/hello_tool_test.rb` (the tool alone) and `test/controllers/mcp_controller_test.rb`
   (through `/mcp`, with a token from `McpHelpers#mcp_token_for`).

**How it fits together:**

- `McpServer` (`app/mcp/mcp_server.rb`) names the server, lists the tools, and builds a stateless
  Streamable HTTP transport per request (the SDK's Rails controller pattern). `McpController` just runs it.
  Stateless means any web process answers any request, and there is no server-sent event stream.
- The transport checks the bearer token before reading the request. `McpTokenVerifier` looks it up in
  Doorkeeper. No token gets a 401 whose `WWW-Authenticate` header points the client at
  `/.well-known/oauth-protected-resource/mcp`; a token without the `mcp` scope gets a 403.
- Doorkeeper (`config/initializers/doorkeeper.rb`) is the authorization server: authorization code with
  PKCE (S256) only, 1-hour access tokens with refresh tokens, secrets stored as digests, tokens accepted
  only in the `Authorization` header. Clients register themselves at `POST /oauth/register`
  (`OauthClientRegistrationsController`, RFC 7591). Deleting a user deletes their grants and tokens.
- The consent page is `app/views/doorkeeper/authorizations/new.html.erb`, in the app's own layout and
  design system. It names where the user will be sent afterwards (`OauthHelper`), because any client can
  register under any name: that host is how a person tells Claude from an impostor. Signed-out users sign
  in (or sign up, or use Google) and come straight back to it. Its forms skip Turbo, and if you turn on a
  Content-Security-Policy, leave `form-action` open: Allow answers with a redirect to the client's site,
  which the browser blocks under `form-action 'self'`.
- The discovery documents (`WellKnownController`) and every URL in them come from `McpServer.origin`:
  `https://APP_HOST`, or `http://localhost:3000` without it. Never build them from the request's `Host`
  header; they tell clients which issuer and resource to trust.
- `/mcp`, the discovery documents and the token, revoke and register endpoints allow any CORS origin, for
  browser-based clients like the MCP Inspector. That is safe because they use tokens, never cookies.

**Errors.** The SDK answers a tool that raises with a JSON-RPC error instead of a 500, so
`McpServer.report_exception` (wired in `config/initializers/mcp.rb`) reports it to Logs. A client's own
mistakes (an unknown tool, bad arguments, a missing scope) are not reported. Don't add `Log` calls to tools.

**Trying it.** In development, `npx @modelcontextprotocol/inspector` and connect to
`http://localhost:3000/mcp`. Claude.ai can't reach localhost: run a tunnel
(`cloudflared tunnel --url http://localhost:3000`) and set `APP_HOST` in `.env` to its hostname
(`config/environments/development.rb` allows that host). In production, add a custom connector in Claude
with `https://<APP_HOST>/mcp`. Nothing to configure.

## Bot protection (reCAPTCHA Enterprise)

Public forms — sign-up and the contact form — are protected with **reCAPTCHA
Enterprise** via the `recaptcha` gem.

```
RECAPTCHA_SITE_KEY               public key rendered into the page
RECAPTCHA_ENTERPRISE_API_KEY     Google Cloud API key used to create assessments
RECAPTCHA_ENTERPRISE_PROJECT_ID  Google Cloud project the key belongs to
```

**It is off unless all three are set.** With no keys the widget is not rendered
and verification is skipped, so a fresh clone can sign up without anyone
provisioning Google Cloud first. `RecaptchaProtection#recaptcha_enabled?` is the
single source of truth and is exposed to views, so the form and the controller
can never disagree about whether a token should be present.

### Protecting another form

```ruby
class ThingsController < ApplicationController
  include RecaptchaProtection

  def create
    @thing = Thing.new(thing_params)
    return render :new, status: :unprocessable_entity unless
      check_recaptcha(action: "thing", model: @thing)
    # ...
  end
end
```

```erb
<%= render "shared/recaptcha", action: "thing" %>
```

The `action` in the view and the controller **must match** — Enterprise treats a
mismatched assessment as invalid, and that is what stops a token minted on a
cheap form being replayed against an expensive one. Failures are added to the
model's errors, so they render with the rest of the form's validation messages.

Notes: the default minimum score is `RecaptchaProtection::DEFAULT_MINIMUM_SCORE`
(0.5, Google's suggested starting point — tune per action with real traffic).

- **Only a verdict on the person rejects:** no token, a low score, or a token
  made for another action. If Google times out or replies with an `error` (a bad
  key, the API off, the free 10,000 a month used up), `check_recaptcha` lets the
  request through and records a `Log` error. The gem's `handle_timeouts_gracefully`
  is **off** on purpose: when it's on, a timeout silently fails the form.
- **The token is fetched on submit** by the partial's script, not on page load,
  because tokens expire after two minutes. Google's script loads once per page
  (async), however many protected forms there are.
- **Google's badge is hidden** (`.grecaptcha-badge`), which its terms allow
  because the partial shows the text disclosure instead.
- **Never in tests.** The partial omits Google's script in the test environment
  (`skip_verify_env`), and the gem skips verification there, so tests never call
  Google. `test/controllers/recaptcha_protection_test.rb` stubs
  `Recaptcha.api_verification_enterprise` to test each kind of reply.

## Sign in with Google

Devise `:omniauthable` with `omniauth-google-oauth2`.

```
GOOGLE_CLIENT_ID
GOOGLE_CLIENT_SECRET
```

**Off unless both are set** — the strategy is not registered and
`google_oauth_enabled?` keeps the button off the sign-in and sign-up pages.
Authorized redirect URI: `https://<host>/users/auth/google_oauth2/callback`.

`omniauth-rails_csrf_protection` is a hard requirement, not a nicety: a GET
request phase is cross-site forgeable (CVE-2015-9284). **Every "Sign in with
Google" control must be a `button_to` (POST), never a `link_to`.**

### The trust rules, in `User.from_omniauth`

1. Known `provider` + `uid` → sign in.
2. A local account already uses this email → link them, **but only if Google
   says it verified the address**. Linking on an unverified email would let
   anyone who can put an address on a Google profile take over the matching
   local account. An account already linked to a different Google `uid` is never
   moved.
3. Otherwise create the account — again only when the email is verified.

New records get a random password because `:validatable` requires one; the user
can set a real one later through password reset. The email is never updated from
Google on later sign-ins: it is the account's identity here, and letting a
Google-side change reassign it would be a takeover vector. Two gotchas worth
knowing: OmniAuth's `InfoHash#name` silently falls back to the email when the
provider sends no name (hence `User.omniauth_name`), and Google reports
verification as either a boolean or the string `"true"`.

Rejections are deliberately vague to the user — spelling out whether an email is
unverified or already linked would tell an attacker whether an account exists.

## Important Patterns

### FriendlyId Usage
Most models use FriendlyId with `use: [:slugged, :finders]`. This means:
- URLs use slugs instead of IDs (e.g., `/articles/my-article-title`)
- Finders work with both slugs and IDs
- Models need a `slug` column (string, indexed)

### Ruby LLM Integration
ruby_llm 2.0, configured in `config/initializers/ruby_llm.rb`: Anthropic and OpenAI keys from `ANTHROPIC_API_KEY`
/ `OPENAI_API_KEY` (or credentials), default model `claude-sonnet-5`. Start a chat with
`current_user.chats.create!(model: "claude-sonnet-5").ask("Hello")`. Upgrade guide for apps forked from a 1.x
starter that have real chats: https://rubyllm.com/next/upgrading/ (don't use this starter's drop migration).

### Vite + Rails Integration
- Vite config base path: `/app/` (see vite.config.js); the only plugins are
  `vite-plugin-ruby` and `@vitejs/plugin-react`.
- Entrypoints are `.jsx`, so the host pages must name the extension:
  `vite_javascript_tag 'admin.jsx'`. Development also needs
  `vite_react_refresh_tag` alongside `vite_client_tag` or Fast Refresh breaks.

### Schema Annotations
Models are annotated with schema info via annotaterb. Run `bin/rails annotaterb:annotate` after migrations to keep comments up to date.


## API Token Authentication

Users have an `auth_token` column for stateless API authentication.

**ApplicationController Methods:**
- `authenticate_with_token` - Token-only auth via `x-api-token` header
- `authenticate_user_or_token` - Token OR Devise session auth
- Both set `@current_user` and work with `current_user` helper

**Usage in controllers:**
```ruby
before_action :authenticate_with_token      # Token only
before_action :authenticate_user_or_token   # Token or session
```

**User model:**
```ruby
user.auth_token                  # Get token
user.regenerate_auth_token       # Generate new token
User.find_by_auth_token(token)   # Find by token
```
