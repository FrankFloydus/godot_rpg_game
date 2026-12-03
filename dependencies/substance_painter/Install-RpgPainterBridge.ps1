[CmdletBinding(SupportsShouldProcess)]
param(
    [string] $PainterPythonRoot = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Adobe/Adobe Substance 3D Painter/python')
)

$ErrorActionPreference = 'Stop'

$profilePath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($PainterPythonRoot)
$packagePath = Join-Path $profilePath 'plugins/rpg_painter_bridge'
$startupPath = Join-Path $profilePath 'startup/rpg_painter_bridge_startup.py'
$sources = [ordered]@{
    (Join-Path $packagePath 'rpg_painter_protocol.py') = Join-Path $PSScriptRoot '../blender/rpg_diffuse_maps/rpg_painter_protocol.py'
    (Join-Path $packagePath '__init__.py') = Join-Path $PSScriptRoot 'rpg_painter_bridge.py'
    $startupPath = Join-Path $PSScriptRoot 'rpg_painter_bridge_startup.py'
}

foreach ($sourcePath in $sources.Values) {
    if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
        throw "The Painter Bridge source file is missing: $sourcePath"
    }
}

if (-not $PSCmdlet.ShouldProcess($profilePath, 'Install RPG Painter Bridge package and startup module')) {
    return
}

$updates = [System.Collections.Generic.List[hashtable]]::new()
$keepBackups = $false

try {
    foreach ($entry in $sources.GetEnumerator()) {
        $destinationPath = $entry.Key
        $destinationDirectory = [IO.Path]::GetDirectoryName($destinationPath)
        $null = [IO.Directory]::CreateDirectory($destinationDirectory)
        $hadPrevious = [IO.File]::Exists($destinationPath)
        if ($hadPrevious) {
            $sourceBytes = [Convert]::ToBase64String([IO.File]::ReadAllBytes($entry.Value))
            $installedBytes = [Convert]::ToBase64String([IO.File]::ReadAllBytes($destinationPath))
            if ($sourceBytes -ceq $installedBytes) {
                continue
            }
        }

        $temporaryName = '.' + [Guid]::NewGuid().ToString('N')
        $update = @{
            Destination = $destinationPath
            Staged = Join-Path $destinationDirectory ($temporaryName + '.tmp')
            Backup = Join-Path $destinationDirectory ($temporaryName + '.bak')
            HadPrevious = $hadPrevious
            Installed = $false
        }
        $updates.Add($update)
        [IO.File]::Copy($entry.Value, $update.Staged)
    }

    foreach ($update in $updates) {
        if ($update.HadPrevious) {
            [IO.File]::Replace($update.Staged, $update.Destination, $update.Backup)
        } else {
            [IO.File]::Move($update.Staged, $update.Destination)
        }
        $update.Installed = $true
    }
} catch {
    $installError = $_
    foreach ($update in $updates) {
        if (-not $update.Installed) {
            continue
        }
        try {
            if ($update.HadPrevious) {
                [IO.File]::Copy($update.Backup, $update.Destination, $true)
            } else {
                [IO.File]::Delete($update.Destination)
            }
        } catch {
            $keepBackups = $true
            Write-Warning "Could not restore $($update.Destination): $_"
        }
    }
    throw $installError
} finally {
    foreach ($update in $updates) {
        [IO.File]::Delete($update.Staged)
        if (-not $keepBackups) {
            [IO.File]::Delete($update.Backup)
        }
    }
}

Write-Output $packagePath
