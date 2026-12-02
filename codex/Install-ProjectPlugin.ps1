[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$workspace = Split-Path -Parent $PSScriptRoot

Push-Location -LiteralPath $workspace
try {
    codex.cmd plugin marketplace add .
    if ($LASTEXITCODE -ne 0) {
        throw 'Codex could not register the repository marketplace.'
    }

    codex.cmd plugin add godot-rpg-game@godot-rpg-game-local
    if ($LASTEXITCODE -ne 0) {
        throw 'Codex could not install the project plugin.'
    }
}
finally {
    Pop-Location
}
