# Putting the demo online (Fly.io)

This puts a copy of the rack design app on the internet at
`https://<name>.fly.dev`, so you can share a link with people. It's a
**demo**: everyone signs in with their name plus one shared password, and the
data goes back to the sample project once a day.

**Cost:** about $4 a month for the database, plus a few cents a day for the
app while someone is using it (it goes to sleep when nobody is). You need a
payment method on your Fly.io account.

## What each file does

| File | What it's for |
|---|---|
| `Dockerfile` | Recipe Fly uses to build the app into a small package. You don't need Docker; Fly builds it on their servers. |
| `fly.toml` | Fly settings: app name, region, sleep when idle, 1 GB of image storage, demo settings. |
| `rel/overlays/bin/*` | Small start-up commands inside the package: `server`, `migrate`, `migrate_and_seed`, `reset_demo`. |
| `lib/rack_designs/demo.ex` | Demo mode: the shared password and the daily reset. Off unless `DEMO_PASSWORD` / `DEMO_RESET_HOURS` are set, so your local app is unchanged. |
| `lib/rack_designs/release.ex` | Lets those start-up commands run migrations and seeds without `mix`. |
| `deploy/fly-demo.ps1` | The script you run. `deploy/fly-demo.cmd` runs it without PowerShell's script blocking. |

## First time (about 15 minutes)

1. **Make a Fly.io account** at <https://fly.io/app/sign-up> and add a card
   under *Billing*.
2. **Install flyctl** (Fly's command-line tool). In PowerShell:

   ```powershell
   iwr https://fly.io/install.ps1 -useb | iex
   ```

   Then close PowerShell and open a new window so it finds `fly`.
3. **Go to the project folder** and run setup:

   ```powershell
   cd $HOME\Documents\RackDesigns\RackDesigns
   deploy\fly-demo.cmd setup
   ```

   It will:
   - sign you in to Fly (opens your browser) if you aren't already,
   - ask for an app name (press Enter for the suggested one), a region
     (`ord` = Chicago is the default) and the **demo password** you'll share,
   - create the app, the database (Managed Postgres, Developer plan), the
     image storage and the secrets,
   - build and deploy. The first build takes 5 to 10 minutes.

   If a step fails, fix what it says and run `setup` again: steps that already
   worked are skipped.
4. Open the link it prints, type any name and the demo password. You'll see
   *Demo - AI Inference Racks*.
5. Commit `fly.toml` (setup wrote your app name into it).

## After that

```powershell
deploy\fly-demo.cmd deploy     # ship your latest code changes (2 to 4 minutes)
deploy\fly-demo.cmd reset      # wipe everything back to the sample project now
deploy\fly-demo.cmd password   # change the demo password
deploy\fly-demo.cmd open       # open the demo in your browser
deploy\fly-demo.cmd logs       # watch what the app is doing (Ctrl+C to stop)
deploy\fly-demo.cmd status     # is it running?
```

## Good to know

- **It sleeps when idle.** The first visit after a quiet spell takes about
  5 to 15 seconds while the app and database wake up. Open it a minute before
  you present.
- **Daily reset.** When the app wakes up and the last reset was over 24 hours
  ago, it deletes all projects and uploaded images and reloads the sample
  data. Change `DEMO_RESET_HOURS` in `fly.toml` (and run `deploy`) to change
  that; remove the line to turn the reset off.
- **Every deploy** runs database migrations first and adds the sample
  project if it's missing (`release_command` in `fly.toml`).
- **Don't put real customer data in the demo.** Sign-in is still just a name
  plus a shared password, and Data Harvesting passwords are stored as plain
  text. Those need fixing (SSO, roles) before real use.
- **Stopping it:** `fly apps destroy <name>` and `fly mpg destroy <cluster id>`
  (find it with `fly mpg list`) delete everything and stop all charges.

## How it works, briefly

`fly deploy` sends this folder to Fly, which builds it with the `Dockerfile`
into a *release* (a self-contained package of the compiled app). Before
switching over, Fly starts a temporary machine that runs
`bin/migrate_and_seed`. Then it starts the app with `bin/server`. The
database address arrives as the `DATABASE_URL` secret (set by
`fly mpg attach`), and `config/runtime.exs` reads it, along with
`SECRET_KEY_BASE`, `DEMO_PASSWORD` and the settings under `[env]` in
`fly.toml`.
