[CmdletBinding()]
param(
    [string] $OutputPath = (Join-Path ([System.IO.Path]::GetTempPath()) 'ai-pipeline-workflow-0.3.3.zip')
)

$ErrorActionPreference = 'Stop'
$package = 'ai_pipeline_workflow'
$source = Join-Path $PSScriptRoot $package
$files = '__init__.py', 'codex_client.py', 'prompt_editor.py', 'project_context.py', 'image_inputs.py', 'candidate_grid.py'
foreach ($name in $files) {
    $filePath = Join-Path $source $name
    if (-not (Test-Path -LiteralPath $filePath -PathType Leaf)) {
        throw "Missing addon file: $filePath"
    }
}

Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$destination = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
if (Test-Path -LiteralPath $destination) {
    throw "Output already exists: $destination"
}
$temporary = Join-Path ([System.IO.Path]::GetDirectoryName($destination)) ('.ai-pipeline-workflow-' + [Guid]::NewGuid().ToString('N') + '.tmp')
try {
    $stream = [System.IO.File]::Open($temporary, [System.IO.FileMode]::CreateNew)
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
    [System.IO.File]::Move($temporary, $destination)
} finally {
    [System.IO.File]::Delete($temporary)
}

Get-Item -LiteralPath $destination | Select-Object -ExpandProperty FullName
