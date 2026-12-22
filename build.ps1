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
    foreach ($match in [regex]::Matches($manifest,'@"(Files\\Perpetuity\\[^"]+)", "([a-f0-9]{64})"')) {
        $hash=(Get-FileHash -LiteralPath (Join-Path build $match.Groups[1].Value)).Hash.ToLowerInvariant()
        $manifest=$manifest.Replace($match.Groups[2].Value,$hash)
    }
    Set-Content build\Payload.cs $manifest -Encoding UTF8
    & "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /optimize+ /platform:x64 /r:System.Web.Extensions.dll /r:System.Drawing.dll /r:System.Windows.Forms.dll /win32icon:installer\P.ico /resource:assets\perpetuity.png,Title.png "/out:build\Install Perpetuity.exe" installer\Alpha.cs build\Payload.cs
    if ($LASTEXITCODE) { throw 'Installer build failed' }
} finally { Pop-Location }

