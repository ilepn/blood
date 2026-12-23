param([string]$Variant)
$ErrorActionPreference = 'Stop'
$blood = "$env:RUNNER_TEMP\ir\blood0.exe"
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
$dumpbin = (Get-Item "$vs\VC\Tools\MSVC\*\bin\Hostx64\x64\dumpbin.exe" | Select-Object -Last 1).FullName
function Show-Exe([string]$Path) {
    $deps = & $dumpbin /NOLOGO /DEPENDENTS $Path | Where-Object { $_ -match '^\s+\S+\.dll\s*$' } | ForEach-Object Trim
    $sub = (& $dumpbin /NOLOGO /HEADERS $Path | Select-String 'subsystem \(').Line.Trim()
    "$(Split-Path $Path -Leaf): $((Get-Item $Path).Length) bytes; $sub; $($deps -join ' ')"
}
Show-Exe $blood
Push-Location blood
& $blood build --std-store "$env:RUNNER_TEMP\std"
if ($LASTEXITCODE) { throw "std store: $LASTEXITCODE" }
Pop-Location
$env:BLOOD_STD_STORE = "$env:RUNNER_TEMP\std"
$out = New-Item -ItemType Directory "$env:RUNNER_TEMP\out"
$failed = @()
# `console` is `gui` without the linker flag: the control for the console window check.
foreach ($name in 'hello', 'clib', 'gui', 'console') {
    if ($name -in 'gui', 'console' -and $Variant -ne 'gui') { continue }
    foreach ($mode in 'release', 'dev') {
        Push-Location "verify\programs\$name"
        $exe = "$out\$name-$mode.exe"
        & $blood build "$name.main" "--$mode" -o $exe
        $code = $LASTEXITCODE
        Pop-Location
        if ($code) { $failed += "$name-$mode build $code"; continue }
        Show-Exe $exe
        $run = Start-Process $exe -Wait -PassThru
        "  exit code here: $($run.ExitCode)"
        $want = switch ($name) { 'gui' { 7 } 'console' { 9 } default { 0 } }
        if ($run.ExitCode -ne $want) { $failed += "$name-$mode run $($run.ExitCode)" }
    }
}
# Nano Server has the UCRT and no Visual C++ runtime, like a new Windows installation.
docker pull -q mcr.microsoft.com/windows/nanoserver:ltsc2025
docker run --rm mcr.microsoft.com/windows/nanoserver:ltsc2025 cmd /c "dir /b C:\Windows\System32\vcruntime140.dll C:\Windows\System32\ucrtbase.dll"
foreach ($exe in Get-ChildItem $out -Filter '*-release.exe') {
    docker run --rm -v "${out}:C:\t:ro" mcr.microsoft.com/windows/nanoserver:ltsc2025 "C:\t\$($exe.Name)"
    "  $($exe.Name) without the VC++ runtime: exit $LASTEXITCODE (0x$('{0:X8}' -f $LASTEXITCODE))"
}
if ($failed) { throw ($failed -join '; ') }
exit 0
