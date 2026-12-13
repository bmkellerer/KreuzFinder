$ErrorActionPreference = 'Stop'

$siteName = 'simple-website-8e1467'
$supabaseUrl = 'https://rtlyzuqrkhtrsmawadmi.supabase.co'
$publishableKey = 'sb_publishable_7sqiCtbsECaBMxSlQK8Wug_EOFZPaVj'

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter wurde nicht gefunden. Prüfe, ob Flutter installiert und im PATH ist.'
}

Push-Location $PSScriptRoot
try {
    flutter build web --release `
        "--dart-define=SUPABASE_URL=$supabaseUrl" `
        "--dart-define=SUPABASE_PUBLISHABLE_KEY=$publishableKey" `
        "--dart-define=KREUZFINDER_BASE_URL=https://$siteName.netlify.app"

    if ($LASTEXITCODE -ne 0) {
        throw "Der Flutter-Web-Build ist mit Exitcode $LASTEXITCODE fehlgeschlagen."
    }
}
finally {
    Pop-Location
}
