<#
  Puts the rack design app online as a demo on Fly.io, and manages it.

  Run from PowerShell in the project folder (or double-click-free: use
  deploy\fly-demo.cmd, which works even if PowerShell blocks scripts):

    deploy\fly-demo.cmd setup      First time only: creates the app, database,
                                   storage and password, then deploys.
    deploy\fly-demo.cmd deploy     Ship your latest code changes.
    deploy\fly-demo.cmd reset      Wipe all demo data and reload the sample project.
    deploy\fly-demo.cmd password   Change the demo password.
    deploy\fly-demo.cmd open       Open the demo in your browser.
    deploy\fly-demo.cmd logs       Watch the app's logs (Ctrl+C to stop).
    deploy\fly-demo.cmd status     Show whether it's running.

  You need a Fly.io account (https://fly.io/app/sign-up) with a payment
  method. The demo costs a few dollars a month: about $4 for the database,
  plus the app only while someone is using it.
#>
param([Parameter(Position = 0)][string]$Command = "help")

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root
$FlyToml = Join-Path $Root "fly.toml"

function Say($text) { Write-Host ""; Write-Host "==> $text" -ForegroundColor Cyan }

# Runs flyctl and stops the script if it fails.
function Invoke-Fly {
  & fly @args
  if ($LASTEXITCODE -ne 0) { throw "This step failed: fly $($args -join ' ')" }
}

# Runs flyctl and returns its output as text, without stopping on errors.
# (Windows PowerShell treats flyctl's progress messages as errors otherwise.)
function Get-FlyOutput {
  $ErrorActionPreference = "Continue"
  $out = & fly @args 2>&1 | Out-String
  $script:FlyExit = $LASTEXITCODE
  return $out
}

function Get-AppName {
  $m = Select-String -Path $FlyToml -Pattern "^app = '([^']+)'"
  return $m.Matches[0].Groups[1].Value
}

function New-Secret([int]$bytes) {
  $b = New-Object byte[] $bytes
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
  return [Convert]::ToBase64String($b)
}

function Read-Default($prompt, $default) {
  $answer = Read-Host "$prompt [$default]"
  if ([string]::IsNullOrWhiteSpace($answer)) { return $default } else { return $answer.Trim() }
}

function Read-DemoPassword {
  do {
    $p = Read-Host "Demo password to share with viewers (at least 8 characters)"
  } while ($p.Length -lt 8)
  return $p
}

function Assert-Flyctl {
  if (-not (Get-Command fly -ErrorAction SilentlyContinue)) {
    Write-Host "flyctl (Fly's command-line tool) isn't installed." -ForegroundColor Yellow
    Write-Host "Install it by pasting this into PowerShell, then open a NEW PowerShell window:"
    Write-Host "  iwr https://fly.io/install.ps1 -useb | iex" -ForegroundColor Green
    exit 1
  }
  Get-FlyOutput auth whoami | Out-Null
  if ($script:FlyExit -ne 0) {
    Say "Signing in to Fly.io (a browser window will open)"
    Invoke-Fly auth login
  }
}

function Invoke-Setup {
  Assert-Flyctl

  Say "Choosing a name and location"
  $current = Get-AppName
  if ($current -ne "rack-designs-demo" -and $current -cmatch "^[a-z0-9-]+$") {
    Write-Host "fly.toml already names the app '$current' (from an earlier run)."
    $default = $current
  } else {
    $suffix = -join ((97..122) | Get-Random -Count 4 | ForEach-Object { [char]$_ })
    $default = "rack-designs-$suffix"
  }
  do {
    $app = Read-Default "App name: lowercase letters, numbers and dashes (becomes https://<name>.fly.dev)" $default
    # Fly only accepts lowercase letters, numbers and dashes, so tidy it up
    $app = ($app.ToLower() -replace "[^a-z0-9-]+", "-").Trim("-")
    if ($app.Length -lt 3 -or $app.Length -gt 62) { Write-Host "Please use 3 to 62 characters." -ForegroundColor Yellow }
  } while ($app.Length -lt 3 -or $app.Length -gt 62)
  Write-Host "Using app name: $app"
  Write-Host "Regions: ord = Chicago, iad = Virginia, dfw = Dallas, sjc = California, lhr = London"
  $region = Read-Default "Region" "ord"
  $password = Read-DemoPassword

  # Write the name and region into fly.toml
  $toml = [IO.File]::ReadAllText($FlyToml)
  $toml = $toml -replace "(?m)^app = '.*'", "app = '$app'"
  $toml = $toml -replace "(?m)^primary_region = '.*'", "primary_region = '$region'"
  $toml = $toml -replace "PHX_HOST = '.*'", "PHX_HOST = '$app.fly.dev'"
  [IO.File]::WriteAllText($FlyToml, $toml)

  # Each step below is skipped if an earlier run already did it, so it's
  # safe to run setup again after fixing a problem.
  Get-FlyOutput status -a $app | Out-Null
  if ($script:FlyExit -eq 0) {
    Say "App '$app' already exists, skipping"
  } else {
    Say "Creating the Fly app '$app'"
    Invoke-Fly apps create $app
  }

  $secrets = Get-FlyOutput secrets list -a $app
  if ($secrets -match "DATABASE_URL") {
    Say "Database already connected, skipping"
  } else {
    Say "Creating the database (Managed Postgres, Developer plan, about `$4/month). This takes a few minutes."
    $clusterId = $null
    $existing = Get-FlyOutput mpg list
    if ($existing -match "$app-db") {
      Write-Host "A database named '$app-db' already exists; using it."
    } else {
      $raw = & fly mpg create --name "$app-db" --region $region --plan dev-256 --json
      if ($LASTEXITCODE -eq 0) {
        try { $clusterId = (($raw | Out-String) | ConvertFrom-Json).id } catch { }
      } else {
        Write-Host ""
        Write-Host "That didn't work with the Developer plan. Trying again with Fly's own questions:" -ForegroundColor Yellow
        Write-Host "pick the cheapest plan offered (Developer, about `$4/month) and region '$region'."
        & fly mpg create --name "$app-db" --region $region
        if ($LASTEXITCODE -ne 0) { throw "Creating the database failed (see the message above)." }
      }
    }
    if (-not $clusterId) {
      & fly mpg list
      $clusterId = Read-Host "Paste the ID of the '$app-db' cluster from the list above"
    }
    Write-Host "Database cluster id: $clusterId"

    Say "Connecting the database to the app (sets DATABASE_URL)"
    Invoke-Fly mpg attach $clusterId -a $app
  }

  Say "Saving secrets (encryption key and demo password)"
  if ($secrets -match "SECRET_KEY_BASE") {
    Invoke-Fly secrets set "DEMO_PASSWORD=$password" --stage -a $app
  } else {
    Invoke-Fly secrets set "SECRET_KEY_BASE=$(New-Secret 64)" "DEMO_PASSWORD=$password" --stage -a $app
  }

  $volumes = Get-FlyOutput volumes list -a $app
  if ($volumes -match "rack_uploads") {
    Say "Image storage already exists, skipping"
  } else {
    Say "Creating 1 GB of storage for uploaded images"
    Invoke-Fly volumes create rack_uploads --size 1 --region $region -a $app --yes
  }

  Invoke-Deploy

  Say "Done!"
  Write-Host "Demo:     https://$app.fly.dev"
  Write-Host "Password: $password"
  Write-Host "Viewers sign in with any name plus that password."
  Write-Host "Your settings are saved in fly.toml; commit it so future deploys use them."
}

function Invoke-Deploy {
  Assert-Flyctl
  Say "Building and deploying (the first build takes 5 to 10 minutes)"
  # --ha=false: one machine, because the image storage volume belongs to one machine
  Invoke-Fly deploy --ha=false
}

switch ($Command.ToLower()) {
  "setup"    { Invoke-Setup }
  "deploy"   { Invoke-Deploy }
  "reset" {
    Assert-Flyctl
    $app = Get-AppName
    Say "Waking the app up (it sleeps when nobody is using it)"
    foreach ($id in ((Get-FlyOutput machine list -a $app --quiet) -split "\s+")) {
      if ($id) { Get-FlyOutput machine start $id -a $app | Out-Null }
    }
    Start-Sleep -Seconds 5
    Say "Resetting demo data on $app"
    Invoke-Fly ssh console -a $app -C "/app/bin/reset_demo"
    Write-Host "Done. Anyone viewing the demo should refresh their page."
  }
  "password" {
    Assert-Flyctl
    $password = Read-DemoPassword
    Invoke-Fly secrets set "DEMO_PASSWORD=$password"
    Write-Host "New demo password is set (the app restarts to pick it up)."
  }
  "open"     { Assert-Flyctl; Invoke-Fly apps open }
  "logs"     { Assert-Flyctl; Invoke-Fly logs }
  "status"   { Assert-Flyctl; Invoke-Fly status }
  default {
    Write-Host "Usage: deploy\fly-demo.cmd <setup | deploy | reset | password | open | logs | status>"
  }
}
