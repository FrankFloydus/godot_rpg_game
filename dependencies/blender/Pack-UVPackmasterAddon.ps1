[CmdletBinding()]
param(
    [string] $OutputPath = (Join-Path ([System.IO.Path]::GetTempPath()) 'uvpackmaster3-addon-3.2.0.zip')
)

$ErrorActionPreference = 'Stop'
$packageFolder = Join-Path $PSScriptRoot 'uvpackmaster-3'
$addonFolder = Join-Path $packageFolder 'uvpackmaster3'
$licensePath = Join-Path $packageFolder 'COPYING'

if (Test-Path -LiteralPath $OutputPath) {
    throw "Output already exists. Supply a new -OutputPath or use the existing archive: $OutputPath"
}

Compress-Archive -LiteralPath $addonFolder, $licensePath -DestinationPath $OutputPath
Get-Item -LiteralPath $OutputPath | Select-Object -ExpandProperty FullName
