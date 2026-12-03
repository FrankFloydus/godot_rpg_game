[CmdletBinding()]
param(
    [string] $OutputPath = (Join-Path ([System.IO.Path]::GetTempPath()) 'rpg-diffuse-maps-1.3.0.zip')
)

$ErrorActionPreference = 'Stop'
$package = 'rpg_diffuse_maps'
$source = Join-Path $PSScriptRoot $package
$files = '__init__.py', 'map_math.py', 'map_io.py', 'material_nodes.py', 'mesh_ao.py', 'curve_controls.py', 'map_thumbnails.py',
    'metallic_map.py', 'map_viewer.py', 'preview_worker.py', 'studio_lighting.py',
    'painter_bridge.py', 'painter_inputs.py', 'rpg_painter_protocol.py'
foreach ($name in $files) {
    $filePath = Join-Path $source $name
    if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
        throw "Missing addon file: $filePath"
    }
}

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$stream = [System.IO.File]::Open($destination, [System.IO.FileMode]::CreateNew)
try {
    $archive = [System.IO.Compression.ZipArchive]::new($stream, [System.IO.Compression.ZipArchiveMode]::Create, $true)
    try {
        foreach ($name in $files) {
            $entry = "$package/$name"
            $null = [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, (Join-Path $source $name), $entry)
        }
    } finally {
        $archive.Dispose()
    }
} finally {
    $stream.Dispose()
}

Get-Item -LiteralPath $destination | Select-Object -ExpandProperty FullName
