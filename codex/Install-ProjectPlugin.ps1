[CmdletBinding()]
param([switch] $UseThisCheckout)

$ErrorActionPreference = 'Stop'
$workspace = Split-Path -Parent $PSScriptRoot
$marketplaceName = 'godot-rpg-game-local'

Push-Location -LiteralPath $workspace
try {
    $marketplaceJson = codex.cmd plugin marketplace list --json
    if ($LASTEXITCODE -ne 0) {
        throw 'Codex could not read its registered marketplaces.'
    }

    $existing = ($marketplaceJson | ConvertFrom-Json).marketplaces |
        Where-Object name -eq $marketplaceName
    if ($existing -and $existing.root -cne $workspace) {
        if ($existing.root -ine $workspace -and !$UseThisCheckout) {
            throw 'The project marketplace points to another checkout. Pass -UseThisCheckout to switch it.'
        }

        codex.cmd plugin marketplace remove $marketplaceName
        if ($LASTEXITCODE -ne 0) {
            throw 'Codex could not remove the previous project marketplace registration.'
        }
    }

    codex.cmd plugin marketplace add .
    if ($LASTEXITCODE -ne 0) {
        throw 'Codex could not register the repository marketplace.'
    }

    codex.cmd plugin add "godot-rpg-game@$marketplaceName"
    if ($LASTEXITCODE -ne 0) {
        throw 'Codex could not install the project plugin.'
    }
}
finally {
    Pop-Location
}
