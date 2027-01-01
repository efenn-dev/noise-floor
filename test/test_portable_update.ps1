# Local launcher regression using two tiny fake installations. No server, game or real player data.
$ErrorActionPreference = "Stop"
$updater = Join-Path $PSScriptRoot "..\tools\portable\update.ps1"
$base = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.shots\updater-$([guid]::NewGuid().ToString('N'))"))
$source = Join-Path $base "source"
$install = Join-Path $base "install"
$pack = Join-Path $base "pack"
$oldTemp = $env:TEMP
$oldApp = $env:APPDATA
try {
    foreach ($dir in @("source", "install\game", "install\godot", "pack\NoiseFloor\game", "pack\NoiseFloor\godot", "temp", "profile")) {
        [void](New-Item -ItemType Directory -Path (Join-Path $base $dir))
    }
    $env:TEMP = Join-Path $base "temp"
    $env:APPDATA = Join-Path $base "profile"
    Set-Content "$install\update_from.txt" $source -Encoding UTF8
    Set-Content "$install\game\version.txt" "legacy"
    Set-Content "$pack\NoiseFloor\game\project.godot" "fixture"
    Set-Content "$pack\NoiseFloor\game\version.txt" "combined"
    Set-Content "$pack\NoiseFloor\game\portable-revision.txt" "revision 200"
    Set-Content "$pack\NoiseFloor\godot\dummy.exe" "fixture"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($pack, "$source\NoiseFloor.zip")
    $fingerprint = (Get-FileHash -LiteralPath "$source\NoiseFloor.zip" -Algorithm SHA256).Hash.ToLower()
    foreach ($case in @(
        @("combined", "revision 200", "Updated."),
        @("combined", "revision 200", "up to date"),
        @("old", "", "no newer release"),
        @("old", "revision 100", "no newer release"),
        @("bad", "revision 300", "release number in the zip")
    )) {
        Set-Content "$source\version.txt" @($case[0], "sha256 $fingerprint", $case[1]) -Encoding ASCII
        $result = (& $updater -Here $install 6>&1 | Out-String)
        if (-not $result.Contains($case[2])) { throw "Expected $($case[2]), got $result" }
        if ((Get-Content "$install\game\version.txt") -ne "combined") { throw "Wrong installed build" }
        Write-Output "Passed $($case[0]) $($case[1]) $($case[2])"
    }
} finally {
    $env:TEMP = $oldTemp
    $env:APPDATA = $oldApp
    # Only this invocation's uniquely named, verified child of the test output directory.
    $allowed = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot "..\.shots"))
    if ((Split-Path -Parent $base) -eq $allowed -and (Split-Path -Leaf $base) -match '^updater-[a-f0-9]{32}$' -and (Test-Path -LiteralPath $base)) {
        Remove-Item -LiteralPath $base -Recurse -Force
    }
}
