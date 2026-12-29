# Readies the window's own Windows build for tool/windows-package.ps1: names its version, puts
# `porelo-host.exe` of that version beside the interface and checks the carried collection. Run from the
# repository's root after `flutter build windows --release`.
#
# Named as the Linux packages are: `<version>~snapshot.<run>` from `main`, `<version>` from a tag
# `v<version>`. The run is the Build's, PORELO_BUILD_RUN, where the Windows workflow names it, so a Windows snapshot
# carries the version of the Linux snapshot of the same commit. Where GITHUB_ENV is set, the version and run go there as PORELO_WINDOWS_VERSION and
# PORELO_WINDOWS_RUN for the steps after this one; the last line printed is the version either way.
#
# The collection tool/host_collection.sh chose comes as PORELO_HOST_COLLECTION_VERSION, _SHA256 and _FILE and is
# compiled into porelo-host.exe, so its `--collection-info` and its check name exactly that one; without them the
# release porelo-host pins stands. The window was built with it as well (tool/collection_defines.sh), and one built with
# another is refused. A release carries only a released collection.
#
# The command that answers for the organization and the forge adapters are put beside it by tool/windows-parts.ps1.
#Requires -Version 7.0
param(
  [string] $Release = 'build/windows/x64/runner/Release',
  [string] $Parts = 'build/parts'
)

$ErrorActionPreference = 'Stop'

$base = ((Select-String -Path pubspec.yaml -Pattern '^version:').Line -replace 'version:\s*', '').Trim() -replace '-SNAPSHOT$', ''
$run = if ($env:PORELO_BUILD_RUN) { $env:PORELO_BUILD_RUN } elseif ($env:GITHUB_RUN_NUMBER) { $env:GITHUB_RUN_NUMBER } else { '0' }
$isRelease = $env:GITHUB_REF -like 'refs/tags/v*'
if ($isRelease) { $version = $base } else { $version = "$base~snapshot.$run" }

$given = @($env:PORELO_HOST_COLLECTION_VERSION, $env:PORELO_HOST_COLLECTION_SHA256, $env:PORELO_HOST_COLLECTION_FILE)
$collectionDefines = @()
if (@($given | Where-Object { $_ }).Count -gt 0) {
  if (@($given | Where-Object { -not $_ }).Count -gt 0) {
    throw 'PORELO_HOST_COLLECTION_VERSION, _SHA256 and _FILE are given all three or none'
  }
  $collectionDefines = @(
    "-Dporelo_host.collection.version=$($given[0])",
    "-Dporelo_host.collection.file=$($given[2])",
    "-Dporelo_host.collection.sha256=$($given[1])"
  )
}

# `porelo-host.exe`, beside the interface and of its version: the interface calls this copy by its path.
dart pub get --directory=packages/porelo_host | Out-Null
if ($LASTEXITCODE -ne 0) { throw "dart pub get refused packages/porelo_host (exit $LASTEXITCODE)" }
dart compile exe packages/porelo_host/bin/porelo_host.dart "-Dporelo_host.version=$version" @collectionDefines -o "$Release/porelo-host.exe"
if ($LASTEXITCODE -ne 0) { Write-Error "porelo-host did not compile (exit $LASTEXITCODE)"; exit 1 }
$said = & "$Release/porelo-host.exe" --version
if ($said -ne $version) { Write-Error "porelo-host says '$said', not $version"; exit 1 }

$collection = (& "$Release/porelo-host.exe" --collection-info) -split ' '
if ($LASTEXITCODE -ne 0 -or $collection.Count -ne 3) { throw 'Cannot read the carried host collection' }
if ($collectionDefines.Count -gt 0 -and ($collection -join ' ') -ne "$($given[0]) $($given[1]) $($given[2])") {
  throw "porelo-host names the collection $($collection -join ' '), not $($given -join ' ')"
}
if ($isRelease -and $collection[0] -notmatch '^\d+\.\d+\.\d+$') {
  throw "A release carries a released collection, not $($collection[0])"
}
Write-Host "porelo-host carries the collection $($collection[0]), SHA-256 $($collection[1])"
$collectionPath = Join-Path $Release $collection[2]
if (-not (Test-Path -PathType Leaf $collectionPath)) { throw "Missing carried collection: $collectionPath" }
$actual = (Get-FileHash -Algorithm SHA256 $collectionPath).Hash.ToLowerInvariant()
if ($actual -ne $collection[1]) { throw "Collection SHA-256: expected $($collection[1]); got $actual" }
# The window sets a server up from this collection: compiled code holds each text it uses as it was written.
$window = [Text.Encoding]::Latin1.GetString([IO.File]::ReadAllBytes((Resolve-Path "$Release/data/app.so")))
foreach ($value in $collection[1], $collection[2]) {
  if (-not $window.Contains($value)) { throw "The window was not built with the collection $($collection[2]), SHA-256 $($collection[1])" }
}

& "$PSScriptRoot/windows-parts.ps1" -Release $Release -Parts $Parts -Released:$isRelease

# The window is stamped with its version by the build before this script; it must be the packages' version.
if ($env:PORELO_WINDOW_VERSION -and $env:PORELO_WINDOW_VERSION -ne $version) {
  throw "The window was built as $env:PORELO_WINDOW_VERSION, its packages are $version"
}
if ($env:GITHUB_ENV) {
  "PORELO_WINDOWS_VERSION=$version" >> $env:GITHUB_ENV
  "PORELO_WINDOWS_RUN=$run" >> $env:GITHUB_ENV
}
$version
