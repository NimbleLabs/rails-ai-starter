# Rails AI Starter

An opinionated Rails 8 starter optimized for building AI-accelerated products with
[Claude Code](https://github.com/anthropics/claude-code). Ships with auth, an admin
SPA, LLM integration and transactional email, and it is built to be run
with NimbleHQ, so you can get from `clone` to shipping in an afternoon.

Built and maintained by [Nimble Labs](https://www.nimblelabs.com).

---

## What's included

- **Your name and look in one file** — `config/app.yml` sets the app's name,
  tagline, fonts, colors and corner style for the site, the admin, email and the
  mobile app. Preview and change it on the admin's Theme page. See
  [Your app's name and look](#your-apps-name-and-look).
- **Quality gate** — `bin/rails quality` runs every test with coverage plus
  RuboCop and Brakeman, and the admin's Quality page shows the result.
- **Auth** — Devise with sign-in / register / logout, optional
  [Sign in with Google](#setting-up-sign-in-with-google), FriendlyId slugs, role
  enum (user / admin), API-token authentication for mobile clients.
- **Bot protection** — optional
  [reCAPTCHA Enterprise](#setting-up-recaptcha-enterprise) on sign-up and the
  contact form, off until you configure it.
- **Analytics** — Ahoy, in your own Postgres, powering the admin dashboard. No
  third-party analytics SDK.
- **Error tracking** — an internal `Log` model with an admin UI at `/admin/logs`
  and email/Slack notification rules. No Rollbar or Sentry.
- **Two React 19 SPAs** — a customer-facing app at `/app/*` and an admin app at
  `/admin/*`, both served via `vite_rails`.
- **MCP server** — `/mcp` lets Claude, ChatGPT, Cursor and other AI apps use
  your app's tools as a signed-in user, with OAuth 2.1 (Doorkeeper) and a
  consent page in your app's look. Ships with one `hello` tool. See
  [Connecting Claude (MCP)](#connecting-claude-mcp).
- **AI** — [`ruby_llm`](https://github.com/crmne/ruby_llm) wired up for OpenAI +
  Anthropic, with `acts_as_chat` / `acts_as_message` models that track tokens
  and tool calls.
- **Email** — `bootstrap-email` for responsive HTML, Ahoy for open/click tracking,
  Mailkick for unsubscribe management, and an `EmailTemplate` model with Action
  Text rich content.
- **Background jobs / cache / Action Cable** — Solid Queue, Solid Cache, Solid
  Cable. No Redis required.
- **Deployment** — Dokku (`git push dokku main`, built with buildpacks), GitHub
  Actions for Brakeman, RuboCop, and tests.
- **Rich text + uploads** — Action Text with Trix, Active Storage with
  `image_processing` variants.

## Tech stack

| Layer | Choice |
| --- | --- |
| Language | Ruby 3.4.13 |
| Framework | Rails 8.1 |
| Database | PostgreSQL |
| Frontend | React 19 + Vite + react-router (admin + user SPAs) |
| Styling | Tailwind CSS 4 |
| Auth | Devise + Google OAuth + token auth for mobile |
| Bot protection | reCAPTCHA Enterprise (optional) |
| Analytics | Ahoy (self-hosted, in Postgres) |
| Error tracking | Internal `Log` model (no third-party service) |
| LLM | ruby_llm (OpenAI + Anthropic) |
| MCP server | `mcp` (official Ruby SDK) + Doorkeeper (OAuth 2.1) |
| Jobs / cache / cable | Solid Queue / Cache / Cable |
| Deployment | Dokku (buildpacks) |
| Email | Action Mailer + Ahoy + Mailkick + Bootstrap Email |

---

## Quick start (Mac)

Fresh Mac? One script installs the toolchain, then `bin/setup` finishes the app.

```bash
git clone https://github.com/NimbleLabs/rails-ai-starter.git
cd rails-ai-starter
bin/install-mac-deps           # Homebrew, Ruby, Postgres 17, Node, Yarn
bin/setup                      # bundle, db:prepare, then bin/dev
```

`bin/install-mac-deps` is idempotent — safe to re-run if something breaks.

**Building a Rails + mobile product?** Use the
[Nimble Labs dev bootstrap](https://github.com/NimbleLabs/dev-bootstrap) instead.
It scaffolds a parent directory containing this Rails starter alongside an Expo
mobile app, with a shared `CLAUDE.md` so Claude Code can work across both.

## Requirements

- macOS (or Linux — adapt `bin/install-mac-deps` accordingly)
- Ruby 3.4.13 (see `.ruby-version`)
- PostgreSQL 17
- Node 20+ with npm (the lockfile is `package-lock.json`; keep only that one: two lockfiles break the Dokku Node buildpack)
- An [Anthropic API key](https://console.anthropic.com) and/or
  [OpenAI API key](https://platform.openai.com) for AI features

## Environment variables

Create a `.env` in the project root (loaded by `dotenv-rails` in development).
`.env.example` documents every variable; copy it with `cp .env.example .env`.

```bash
OPENAI_API_KEY=sk-...
ANTHROPIC_API_KEY=sk-ant-...

SLACK_WEBHOOK_URL=                   # optional, error-log notifications
MAIL_FROM=                           # from address for outgoing mail
SOLID_QUEUE_IN_PUMA=true             # production: run jobs inside the web process
WHATS_NEW_FEED_URL=                  # optional, NimbleHQ feed for /whats-new
NIMBLEHQ_METRICS_TOKEN=              # optional, lets NimbleHQ read daily traffic

RECAPTCHA_SITE_KEY=                  # optional, bot protection
RECAPTCHA_ENTERPRISE_API_KEY=
RECAPTCHA_ENTERPRISE_PROJECT_ID=

GOOGLE_CLIENT_ID=                    # optional, Sign in with Google
GOOGLE_CLIENT_SECRET=
```

`DATABASE_URL` is auto-configured by `config/database.yml` for development.

**Everything optional is genuinely optional.** Leave the reCAPTCHA and Google
variables blank and those features switch themselves off — no widget is
rendered, no verification runs, and the "Continue with Google" button does not
appear. A fresh clone signs up and runs its test suite without a Google Cloud
account. Set them when you want them; see the two sections below.

---

## Your app's name and look

`config/app.yml` holds the app's name, initials, tagline and look: a heading
font and a body font from an approved list of Google Fonts, a primary and a
secondary color, and a corner style (sharp, soft or round). Everything else
(hover shades, dark mode, text on buttons) is derived from those.

- **Starting a project:** `bin/new-app --name "Acme Recipes" --display-font Fraunces
  --body-font Inter --primary "#0f766e" --corners round` writes the file and gives
  the mobile app the same look. Leave the look options out to keep the starter's.
- **Changing it:** open `/admin/theme`, start from a preset or pick fonts and
  colors, and watch the light and dark preview. In development **Save** writes
  `config/app.yml`; commit it. In production the page previews and lets you copy
  the YAML.
- **Mobile:** after changing it, run `bin/sync-mobile-theme` to regenerate the
  Expo app's `src/constants/branding.ts` and install its fonts.
- **Icons and link previews:** `public/favicon.svg`, `favicon.png` and
  `og-image.png` are placeholders that say "Starter". Run `bin/rails brand:images`
  (needs `brew install vips`) to draw your app's from `config/app.yml` and commit
  them, or replace them with designed ones of the same names and sizes.

## Running locally

```bash
bin/dev                        # starts Rails, Vite, and Tailwind CSS together
bin/rails server               # Rails only (port 3000)
bin/vite dev                   # Vite dev server only
```

Visit <http://localhost:3000>.

## Testing

```bash
bin/rails quality              # every test + coverage + RuboCop + Brakeman; writes quality/report.json
bin/rails test                 # all tests except system tests
bin/rails test:system          # system (browser) tests only
bin/rails test test/models/user_test.rb
```

`bin/rails quality` is the gate for every change: it fails on a failing or skipped test, coverage below the
minimum or dropping since the last committed report, a RuboCop offense or a Brakeman warning. Commit the
`quality/report.json` it writes along with your change. It deploys with the code, and the admin's **Quality**
page (`/admin/quality`) shows it in production, including whether the running code has changed since the
suite last ran. Line-by-line coverage is in `coverage/index.html`.

## Code quality

```bash
bin/rubocop                    # lint (omakase style)
bin/rubocop -a                 # auto-fix
bin/brakeman                   # security scan
bin/importmap audit            # JS dependency audit
bin/rails annotaterb:annotate  # refresh model schema comments
```

---

## Project structure

```
app/
  controllers/
    api/v1/               # JSON API for mobile clients
  javascript/
    app/                  # customer React SPA (/app/*)
    admin/                # admin React SPA (/admin/*)
    components/ui/        # shared React component kit (both SPAs)
    lib/                  # api client + data hooks
    entrypoints/          # Vite entrypoints
  models/
    user.rb               # Devise + roles + API tokens + Mailkick subs
    article.rb            # Action Text + Active Storage + FriendlyId
    chat.rb / message.rb  # ruby_llm acts_as_chat
config/
  routes.rb               # Devise + REST + namespaced API
bin/
  setup                   # idempotent app setup
  install-mac-deps        # idempotent toolchain installer
  dev                     # foreman-style dev server
```

## Authentication for mobile clients

Users have an `auth_token` column. To call the API from a mobile app:

```http
GET /api/v1/users/current HTTP/1.1
x-api-token: <user.auth_token>
```

`ApplicationController` exposes:
- `authenticate_with_token` — token-only (best for API-only endpoints)
- `authenticate_user_or_token` — token OR Devise session (for hybrid endpoints)

Both populate `current_user` the same way Devise does.

## Connecting Claude (MCP)

The app is an [MCP](https://modelcontextprotocol.io) server at `/mcp`. Anyone
with an account can connect an AI app to it and use its tools as themselves.
In Claude, open **Settings → Connectors → Add custom connector** and enter
`https://<APP_HOST>/mcp`. Claude registers itself, sends you to sign in and
approve on the consent page, and can then call the `hello` tool. Nothing to
configure: it uses `APP_HOST`, which every deployed app already has.

To try it from your laptop, run the MCP Inspector
(`npx @modelcontextprotocol/inspector`) and connect to
`http://localhost:3000/mcp`. Claude.ai can't reach `localhost`, so for that run
a tunnel (`cloudflared tunnel --url http://localhost:3000`) and set `APP_HOST`
in `.env` to the tunnel's hostname.

Add a tool: copy `app/mcp/hello_tool.rb`, then add the class to
`McpServer::TOOLS`. See "MCP server" in `CLAUDE.md`.

## Setting up Sign in with Google

Optional. Leave `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` unset and the button
never appears.

You need a Google Cloud project. Everything below happens in the
[Google Cloud Console](https://console.cloud.google.com/) — pick or create your
project in the picker at the top first, since every link is project-scoped.

> Google reorganizes this part of the console periodically. The consent screen
> now lives under **Google Auth Platform**; older guides call it
> *APIs & Services → OAuth consent screen*, which redirects there. If a link
> below lands somewhere unexpected, search the console for the page name.

**1. Configure the consent screen** — [Google Auth Platform → Branding](https://console.cloud.google.com/auth/branding)

This is what users see on Google's own permission page. Set an app name, a
support email, and your logo. Choose **External** as the user type unless
everyone signing in is inside your Google Workspace org.

While you are only testing, the app stays in *Testing* mode and you must add
each tester under [Audience](https://console.cloud.google.com/auth/audience) —
sign-in fails for anyone not on that list. Publishing removes the limit. Because
we only request `email` and `profile` (both non-sensitive), publishing does
**not** require Google's verification review.

**2. Create the OAuth client** — [APIs & Services → Credentials](https://console.cloud.google.com/apis/credentials)

*Create credentials → OAuth client ID → Web application.*

| Field | Value |
| --- | --- |
| Authorized JavaScript origins | `http://localhost:3000` |
| Authorized redirect URIs | `http://localhost:3000/users/auth/google_oauth2/callback` |

Add your real origin and callback for production too:
`https://your-domain.com/users/auth/google_oauth2/callback`.

The callback path is fixed by Devise's OmniAuth routing — it is
`/users/auth/<provider>/callback`, so for this app:

```
/users/auth/google_oauth2/callback
```

Confirm it any time with `bin/rails routes | grep google`. It must match what
you enter in the console **exactly** — scheme, host, port and path. A mismatch
is the single most common failure here, and Google reports it as
`redirect_uri_mismatch`.

**3. Put the credentials in `.env`**

```bash
GOOGLE_CLIENT_ID=1234567890-abcdefg.apps.googleusercontent.com
GOOGLE_CLIENT_SECRET=GOCSPX-...
```

Restart `bin/dev` — the OmniAuth strategy is registered at boot, so a running
server will not pick up new credentials.

**4. Check it**

Visit `/users/sign-in`. "Continue with Google" should now be there. Sign in with
a Google account and you should land back on the site signed in.

Notes worth knowing:

- The button is a **POST**, not a link. `omniauth-rails_csrf_protection` rejects
  a GET request phase because it is cross-site forgeable
  ([CVE-2015-9284](https://nvd.nist.gov/vuln/detail/CVE-2015-9284)). If you add
  your own Google button anywhere, use `button_to`.
- An account is only linked to an existing local user when Google reports the
  email as **verified**. See "Sign in with Google" in `CLAUDE.md` for the full
  trust rules.
- Google accounts get a random password so Devise's `:validatable` is satisfied;
  users can set a real one later through password reset.

## Setting up reCAPTCHA Enterprise

Optional. Leave the three `RECAPTCHA_*` variables unset and no widget renders and
no verification runs. It protects sign-up and the contact form.

**1. Enable the API** —
[Enable reCAPTCHA Enterprise](https://console.cloud.google.com/apis/library/recaptchaenterprise.googleapis.com)

Same project as above is fine. The API must be enabled before a key will verify
anything.

**2. Create a site key** — [Google Cloud Fraud Defense](https://console.cloud.google.com/security/recaptcha)
(Google's new name for reCAPTCHA in the console) → *Keys* → *Create key*.

| Field | Value |
| --- | --- |
| Display name | Anything, e.g. your app's name |
| Application type | **Web** |
| Domain list | Your production domain, plus `localhost` if you want it in development. A domain covers its subdomains, so `www.` needs no entry of its own |
| Disable domain verification | Leave **off** |

Then *Create key*, skipping *Next step (optional)*. Keys are score-based by
default, which is what this app wants: the invisible v3-style flow that scores
the request rather than showing a checkbox. The ID you get is
`RECAPTCHA_SITE_KEY`. It is public and rendered into the page.

**3. Create an API key** — [APIs & Services → Credentials](https://console.cloud.google.com/apis/credentials)

*Create credentials → API key.* This one is secret; the server uses it to create
assessments. Restrict it — *Edit API key → API restrictions → Restrict key →
reCAPTCHA Enterprise API* — so a leak can't be used against your other Google
services. Leave *Application restrictions* at *None*: the calls come from the
server, not a browser, so a website restriction would refuse every one of them.

**4. Put all three in `.env`**

```bash
RECAPTCHA_SITE_KEY=6Lc...                    # public, rendered in the page
RECAPTCHA_ENTERPRISE_API_KEY=AIza...         # secret, server-side assessments
RECAPTCHA_ENTERPRISE_PROJECT_ID=my-project   # the project ID, not its name
```

`RECAPTCHA_ENTERPRISE_PROJECT_ID` is the project **ID** (e.g. `my-app-42817`),
which is not always the display name — the picker in the console shows both.

Restart `bin/dev`, then load `/users/register`. You should see the "Protected by
reCAPTCHA" notice under the form, and Google's badge in the corner.

Notes worth knowing:

- All three variables are required. Set only some and the feature stays off, on
  purpose, rather than half-working.
- The default pass mark is a score of **0.5** (Google's suggested starting
  point). Tune it once you have real traffic — the right threshold depends
  heavily on your audience. See `RecaptchaProtection::DEFAULT_MINIMUM_SCORE`.
- Only Google's verdict on the person turns them away: no token, a low score,
  or a token made for a different form. If Google can't be reached, or answers
  with an error about the setup (a wrong key, the API switched off, the free
  allowance used up), the request goes through and the error goes on the
  admin dashboard's error list. An outage or a typo shouldn't cost you a sign-up.
- The token is fetched as the form is sent, not when the page loads. Tokens
  last two minutes, and a long message takes longer than that to write.
- Without billing on the Google Cloud project, the free allowance is 10,000
  checks a month, shared by every site in the same Google Cloud organization.
  A check happens only when a protected form is sent, not on page views.
- Google's floating badge is hidden. Its rules allow that because the form
  shows the "Protected by reCAPTCHA" text instead.
- The test suite never calls Google. The gem skips verification in the test
  environment, so you don't need keys to run `bin/rails test`.
- To protect another form, see "Bot protection" in `CLAUDE.md` — it is a concern
  include, one guard line in the controller, and one partial in the view.

## Deployment notes for these features

Both features are configured per environment, so production needs its own setup:

- **Google** — add the production callback to the same OAuth client under
  *Authorized redirect URIs*: `https://your-domain.com/users/auth/google_oauth2/callback`.
  One client can hold several URIs, so localhost and production can coexist. Set
  `GOOGLE_CLIENT_ID` / `GOOGLE_CLIENT_SECRET` on the server. If your consent
  screen is still in *Testing*, publish it or real users cannot sign in.
- **reCAPTCHA** — add your production domain to the site key's domain list, and
  set the three `RECAPTCHA_*` variables on the server. The same key works for
  both environments once `localhost` and the real domain are both listed.
- Neither feature blocks a deploy: with the variables unset, the app runs
  exactly as it does today, minus the button and the widget.

Set them on the server with `dokku config:set`.

## Deployment

Apps deploy to [Dokku](https://dokku.com/) with a git push. `app.json` runs the
migrations before each release:

```bash
git push dokku main
```

NimbleHQ's launcher sets up the server for each app it launches, and Dokku builds
the app with buildpacks. The server has what the buildpacks install and nothing
more, which is why images are made at development time (`bin/rails brand:images`)
rather than on the server.

Apps run with NimbleHQ deploy after every change: `main` is production. See
"How work happens here: NimbleHQ" in [`CLAUDE.md`](./CLAUDE.md).

---

## Working with Claude Code

This repo is designed for Claude Code as a pair programmer. See
[`CLAUDE.md`](./CLAUDE.md) for the orientation file Claude reads on startup —
it documents the architecture, conventions, and common workflows.

A few prompts to try after `claude` starts:

- "Explain how the two React SPAs share state with Rails."
- "Add a new model `Project` with FriendlyId slugs and a `/projects` REST resource."
- "Wire up a new `/api/v1/projects` endpoint that authenticates by token."

## License

MIT.
