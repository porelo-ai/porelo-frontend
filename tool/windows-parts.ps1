# Puts the command that answers for the organization and the forge adapters beside the window's own Windows build, for
# tool/windows-prepare.ps1. They come as the archives tool/client_parts.sh fetched into the folder -Parts, named by
# PORELO_CLIENT_VERSION, _SHA256 and _FILE and PORELO_ADAPTERS_VERSION, _SHA256 and _FILE. Both are checked again and
# unpacked, the adapters as they are, and each program is asked once; no forge is named here. Their licenses go to
# licenses/<product>. With -Released only released ones are taken.
#Requires -Version 7.0
param(
  [Parameter(Mandatory)] [string] $Release,
  [Parameter(Mandatory)] [string] $Parts,
  [switch] $Released
)

$ErrorActionPreference = 'Stop'

# Unpacks one carried archive beside the interface once its bytes are the ones named, never over a file already there.
# -Licenses is the folder of its licenses in the archive.
function Add-Part([string] $Name, [string] $PartVersion, [string] $Sha256, [string] $File, [string] $Licenses) {
  if (-not ($PartVersion -and $Sha256 -and $File)) { throw "$Name is named by its version, SHA-256 and file, all three" }
  if ($Released -and $PartVersion -notmatch '^\d+\.\d+\.\d+$') { throw "A release carries a released $Name, not $PartVersion" }
  $archive = Join-Path $Parts $File
  if (-not (Test-Path -PathType Leaf -LiteralPath $archive)) { throw "Missing archive of ${Name}: $archive" }
  $got = (Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash.ToLowerInvariant()
  if ($got -ne $Sha256) { throw "$Name SHA-256: expected $Sha256; got $got" }
  # Below the interface's own folder, since a folder is moved within one drive alone.
  $unpacked = Join-Path $Release ".$Name"
  Expand-Archive -LiteralPath $archive -DestinationPath $unpacked
  $texts = Join-Path $unpacked $Licenses
  if (-not (Get-ChildItem -File -Recurse -LiteralPath $texts -ErrorAction SilentlyContinue)) {
    throw "$Name comes without its licenses"
  }
  $kept = Join-Path $Release 'licenses'
  New-Item -ItemType Directory -Force -Path $kept | Out-Null
  Move-Item -LiteralPath $texts -Destination (Join-Path $kept $Name)
  foreach ($each in Get-ChildItem -Force -LiteralPath $unpacked | Where-Object Name -ne 'licenses') {
    $place = Join-Path $Release $each.Name
    if (Test-Path -LiteralPath $place) { throw "$Name brings $($each.Name), which is there already" }
    Move-Item -LiteralPath $each.FullName -Destination $place
  }
  Remove-Item -Recurse -Force -LiteralPath $unpacked
  Write-Host "The app carries $Name $PartVersion, SHA-256 $Sha256"
}
Add-Part 'porelo-client' $env:PORELO_CLIENT_VERSION $env:PORELO_CLIENT_SHA256 $env:PORELO_CLIENT_FILE 'licenses'
Add-Part 'porelo-adapters' $env:PORELO_ADAPTERS_VERSION $env:PORELO_ADAPTERS_SHA256 $env:PORELO_ADAPTERS_FILE 'licenses/porelo-adapters'
$clientSaid = (& "$Release/porelo-client.exe" --version) -join ' '
# An archive's version writes `-snapshot.` where the program says `~snapshot.`.
$says = $env:PORELO_CLIENT_VERSION -creplace '-snapshot\.', '~snapshot.'
# The version as a whole word: a snapshot's name holds that of the release it leads to.
if ($LASTEXITCODE -ne 0 -or ($clientSaid -split '\s+') -cnotcontains $says) {
  throw "porelo-client says '$clientSaid', not $says"
}
$adapters = @(Get-ChildItem -Directory -LiteralPath "$Release/adapters" -ErrorAction SilentlyContinue)
if ($adapters.Count -eq 0) { throw 'The app carries no forge adapter, so no organization could be read' }
foreach ($adapter in $adapters) {
  $described = (& (Join-Path $adapter.FullName 'adapter.exe') describe) -join "`n"
  if ($LASTEXITCODE -ne 0 -or -not $described) { throw "The adapter $($adapter.Name) does not describe itself (exit $LASTEXITCODE)" }
  Write-Host "The app carries the adapter $($adapter.Name)"
}
