# Names the key files in -Folders that are not in the list -Before, one path a line, but for the empty key container
# "J2SE", which a Java program compiled to native code, such as porelo-client, leaves when it runs: a file
# of 45 bytes that holds the container's name and no key. Windows ends its name with the machine's own id.
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Before,
    [Parameter(Mandatory)] [string[]] $Folders
)
$ErrorActionPreference = 'Stop'
$was = @(Get-Content -LiteralPath $Before)
foreach ($folder in $Folders) {
    if (-not (Test-Path -LiteralPath $folder)) { continue }
    foreach ($file in Get-ChildItem -LiteralPath $folder -File -Recurse -Force) {
        if ($file.FullName -in $was) { continue }
        if ($file.Name -match '^83aa4cc77f591dfc2374580bbd95f6ba_[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' -and
            $file.Length -eq 45 -and
            [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes($file.FullName)).Contains('J2SE')) {
            Write-Host "Left out: the empty key container J2SE, $($file.FullName)"
            continue
        }
        $file.FullName
    }
}
