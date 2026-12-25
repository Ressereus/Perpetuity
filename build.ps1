$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try {
    node source/build.cjs --release
    if ($LASTEXITCODE) { throw 'Luau packaging failed' }
    & .\native\build.cmd
    if ($LASTEXITCODE) { throw 'Native build or tests failed' }
    $out='build\Files\Perpetuity'
    New-Item -ItemType Directory -Force "$out\plugins","$out\scripts" | Out-Null
    Copy-Item release\plugins\InPerpetuity.asi "$out\plugins" -Force
    Copy-Item source\release\Perpetuity\scripts\* "$out\scripts" -Recurse -Force
    Copy-Item source\art\InPerpetuityFonts "$out\scripts" -Recurse -Force
    # Refresh only our files. Keep VISE pinned to the published runtime.
    $manifest = Get-Content -Raw installer\Payload.cs
    # Refresh each allowlisted entry from its own file. Do not replace by hash
    # value: two new entries may share the same placeholder or identical bytes.
    $manifest=[regex]::Replace($manifest,'@"(?<path>Files\\Perpetuity\\[^"]+)", "(?<hash>[a-f0-9]{64})"',{
        param($match)
        $hash=(Get-FileHash -LiteralPath (Join-Path build $match.Groups['path'].Value)).Hash.ToLowerInvariant()
        '@"' + $match.Groups['path'].Value + '", "' + $hash + '"'
    })
    Set-Content build\Payload.cs $manifest -Encoding UTF8
    $csc="$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
    $setupArgs=@('/nologo','/optimize+','/platform:x64','/r:System.IO.Compression.dll',
        '/r:System.Web.Extensions.dll','/r:System.Drawing.dll','/r:System.Windows.Forms.dll',
        '/resource:installer\VISE-compatible.txt,VISE-compatible.txt',
        'installer\Alpha.cs','installer\Update.cs','build\Payload.cs')
    Copy-Item installer\VISE-compatible.txt build\VISE-compatible.txt -Force
    & $csc /target:exe /main:Perpetuity.UpdateTests /out:build\UpdateTests.exe @setupArgs installer\UpdateTests.cs
    if ($LASTEXITCODE) { throw 'Updater test build failed' }
    & .\build\UpdateTests.exe
    if ($LASTEXITCODE) { throw 'Updater tests failed' }
    & $csc /target:winexe /win32icon:installer\P.ico /resource:assets\perpetuity.png,Title.png "/out:build\Install Perpetuity.exe" @setupArgs
    if ($LASTEXITCODE) { throw 'Installer build failed' }
} finally { Pop-Location }
