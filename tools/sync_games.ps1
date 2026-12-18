# Syncs canonical games & shared sprites from sd_games_examples into Android assets and Linux dist.
$ErrorActionPreference = "Stop"

$Root = Split-Path -Parent $PSScriptRoot
$RawGen = Join-Path $PSScriptRoot "gen_raw_sprites.py"
if (Test-Path $RawGen) {
  python $RawGen
  if ($LASTEXITCODE -ne 0) { throw "gen_raw_sprites.py failed" }
}
$Src  = Join-Path $Root "sd_games_examples"
$Dsts = @(
  (Join-Path $Root "LelaKartAndroid\app\src\main\assets\games"),
  (Join-Path $Root "LelaKartLinux\dist\lolakart\games")
)

$Folders = @("_shared_sprites", "lola_kart", "flappy_lola", "lola_snack_catch")

foreach ($Dst in $Dsts) {
  if (-not (Test-Path $Dst)) {
    New-Item -ItemType Directory -Path $Dst -Force | Out-Null
  }
  foreach ($Name in $Folders) {
    $From = Join-Path $Src $Name
    $To   = Join-Path $Dst $Name
    if (-not (Test-Path $From)) {
      throw "Source folder missing: $From"
    }
    if (Test-Path $To) {
      Remove-Item -Path $To -Recurse -Force
    }
    Copy-Item -Path $From -Destination $To -Recurse -Force
    $Count = (Get-ChildItem -Path $To -Recurse -File).Count
    Write-Host "Synced $Name -> $To ($Count files)"
  }
}

Write-Host "All games & shared sprites synced cleanly."
