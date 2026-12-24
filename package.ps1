Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$addonRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$tocPath = Join-Path $addonRoot "FishTab.toc"
$version = "1.0.0"
if (Test-Path $tocPath) {
    $m = Select-String -Path $tocPath -Pattern "^##\s*Version:\s*(.+)$" | Select-Object -First 1
    if ($m) { $version = $m.Matches[0].Groups[1].Value.Trim() }
}

$outDir = Join-Path $addonRoot "Releases"
if (-not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }

$zipPath = Join-Path $outDir ("FishTab-" + $version + ".zip")
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

$includeFiles = @(
    "FishTab.toc",
    "Bindings.xml",
    "LICENSE",
    "README.md",
    "Core.lua",
    "Theme.lua",
    "ZoneData.lua",
    "Tracker.lua",
    "UI.lua"
)

$zip = [System.IO.Compression.ZipFile]::Open($zipPath, [System.IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($rel in $includeFiles) {
        $fullPath = Join-Path $addonRoot ($rel -replace "/", "\")
        if (-not (Test-Path $fullPath)) {
            throw "Missing expected addon file: $rel"
        }
        $entryName = "FishTab/" + $rel
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $fullPath, $entryName, [System.IO.Compression.CompressionLevel]::Optimal) | Out-Null
    }
} finally {
    $zip.Dispose()
}

Write-Output "Created clean CurseForge archive: $zipPath"
$verify = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    Write-Output ("Entries (" + $verify.Entries.Count + "):")
    foreach ($e in $verify.Entries) {
        Write-Output ("  " + $e.FullName)
    }
} finally {
    $verify.Dispose()
}
