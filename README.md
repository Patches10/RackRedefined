# Rack Designs

A web app for AHEAD Rack Assembly design work. It replaces the Excel design
workbooks: every sheet tab is a screen in the app, all backed by one shared
database, and several people can work in the same project at once.

Built with Elixir, Phoenix LiveView and PostgreSQL.

## What's in it

Each project has these tabs (the old workbook sheets):

| Tab | What it does |
|---|---|
| Overview | Project details, status (Draft → In review → Approved → Released), rack totals, design checks, exports |
| Rack Elevation | Drag parts from the catalog onto U slots, drag devices to move them, front/rear view, 0U PDUs, weight and power per rack. Overlaps and out-of-rack placements are refused |
| BOM | Rolled up automatically from the elevation, loose items (rails, enclosures, spares) and the cable plan |
| Cable Plan | Every cable A end to B end. Port pickers come from each part's port list, and ports already in use are greyed out |
| Cable Designation | Sequential (`D0001`, `M0001`, `P0001`) or location-based (`R01-U40-Eth1/1`) IDs, editable, with duplicate detection |
| Port Mapping | Every port of every device and where it goes |
| Cable Counts | Power, data and management cables grouped by media, length and color |
| Label Designations | Device labels and both ends of every cable, exported as a Signal text-file label (`LINE_1..LINE_3`) |
| Data Harvesting | Fields to capture per device (hostname, MAC, passwords...) in a grid that saves cell by cell |
| Build Instructions | Ordered steps with text and an image each |
| Tech Checklist | Sections of checks; ticking one records who and when |
| Version Notes | Change log, optionally starting a new revision (R1, R2...) |

There's also a shared **Parts catalog**. A part's ports are written in one
line, e.g. `Eth1/1-48:data:SFP28, mgmt0:mgmt:RJ45, PSU1-2:power:C14`; ranges
expand into individual ports.

**Working together:** everyone in a project sees changes as they happen. The
coloured circles at the top right show who's in the project, and dots in the
tab list show which tab each person is on. Sign-in is just a name for now
(see "Next steps").

## Running it on Windows

1. **Install Erlang and Elixir** by following the Windows steps at
   <https://elixir-lang.org/install.html#windows> (they cover Erlang too).
   Close and reopen PowerShell, then check: `elixir --version` (needs 1.15+).
2. **Install PostgreSQL 16** from <https://www.postgresql.org/download/windows/>.
   Set the password for the `postgres` user to `postgres`, or change
   `config/dev.exs` to match yours. (If you have Docker Desktop, `docker
   compose up -d` in this folder starts one instead.)
3. In this folder:

   ```powershell
   mix setup        # fetch deps, create DB, migrate, seed demo data, build assets
   mix phx.server   # start the app
   ```

4. Open <http://localhost:4000>, enter your name, and open
   *Demo - AI Inference Racks*.

To let teammates on your network use it, change `ip: {127, 0, 0, 1}` to
`ip: {0, 0, 0, 0}` in `config/dev.exs` and share `http://<your-pc-name>:4000`.

If PowerShell refuses to run scripts (the `npm.ps1 cannot be loaded` error),
run once: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned`. This app
doesn't need npm, though.

Useful commands:

```powershell
mix test                 # run the test suite
mix ecto.reset           # wipe the database and re-seed the demo project
iex -S mix phx.server    # run with an interactive Elixir shell
```

## Putting a demo online

To share the app with people outside your network, deploy it to Fly.io with
`deploy\fly-demo.cmd setup`. Step-by-step instructions are in
[deploy/README.md](deploy/README.md).

## Where things are

```
lib/rack_designs/
  catalog.ex, catalog/            parts and the port-list parser (port_spec.ex)
  projects.ex, projects/          projects and every workbook section (schemas)
  projects/designation.ex         cable designation schemes
  reports.ex                      BOM, counts, port map, labels, harvest, design checks
  exports.ex                      CSV / TXT files
  integrations.ex                 Signal, Salesforce and Jira adapter interfaces (not connected yet)
  events.ex                       domain events integrations will listen to
  storage.ex                      where uploaded images are kept
lib/rack_designs_web/
  live/project_live/show.ex       the project page, presence and live updates
  live/project_live/*_tab.ex      one file per tab
  live/catalog_live/index.ex      parts catalog
  user_auth.ex                    name-based sign-in (placeholder for SSO)
assets/js/app.js                  the drag-and-drop hook for the rack elevation
priv/repo/migrations, seeds.exs   database tables and demo data
```

How a change flows: a screen calls a function in `RackDesigns.Projects`,
which saves it and broadcasts `{:project_changed, ...}`. Every open browser on
that project reloads it and re-renders. `RackDesigns.Events` gets the same
change, which is where integrations will hook in.

## Next steps (not built yet)

- **Integrations.** Signal, Salesforce and Jira each have an interface in
  `lib/rack_designs/integrations.ex` and a do-nothing adapter. Building one
  means writing a module that implements it and switching it on in config.
  `Integrations.design_payload/1` already produces the design as plain data
  for Signal.
- **Sign-in** through company SSO (Okta) instead of typing a name.
- **Hosting** on a shared server so the team isn't relying on one PC.
