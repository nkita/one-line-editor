# Run in a Visual Studio Developer PowerShell with the Windows SDK installed.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $root
$previous = [Environment]::GetEnvironmentVariable('CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_RUSTFLAGS', 'Process')
try {
    Get-Command rc.exe -ErrorAction Stop | Out-Null
    $version = [regex]::Match((Get-Content -LiteralPath 'Cargo.toml' -Raw),
        '(?m)^version\s*=\s*"([0-9]+\.[0-9]+\.[0-9]+)"\s*$').Groups[1].Value
    if (-not $version) { throw 'Missing workspace version in Cargo.toml.' }
    $target = 'x86_64-pc-windows-msvc'
    $env:CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_RUSTFLAGS = '-C target-feature=+crt-static'
    cargo build --locked --target $target --release -p lvt-app
    if ($LASTEXITCODE -ne 0) { throw "Release build failed ($LASTEXITCODE)." }

    $name = "lvt-v$version-windows-x64"
    $dist = Join-Path $root 'dist'
    $archive = Join-Path $dist "$name.zip"
    $exe = Join-Path $root "target/$target/release/lvt.exe"
    if ((Get-Item -LiteralPath $exe).VersionInfo.ProductVersion -ne $version) {
        throw 'The executable version does not match Cargo.toml.'
    }
    if (Test-Path -LiteralPath $archive) { throw "Archive already exists: $archive" }

    $staging = Join-Path $dist ([Guid]::NewGuid().ToString('N'))
    $folder = Join-Path $staging $name
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    try {
        Copy-Item -LiteralPath $exe, (Join-Path $root 'LICENSE'), (Join-Path $root 'README.md') -Destination $folder
        Compress-Archive -LiteralPath $folder -DestinationPath $archive
        $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
        [IO.File]::WriteAllText("$archive.sha256", "$hash  $name.zip" + [char]10, [Text.Encoding]::ASCII)
        Write-Output $archive
        Write-Output $hash
    } finally {
        $resolved = (Resolve-Path -LiteralPath $staging).Path
        if ((Split-Path -Parent $resolved) -eq (Resolve-Path -LiteralPath $dist).Path -and
                (Split-Path -Leaf $resolved) -match '^[a-f0-9]{32}$') {
            Remove-Item -LiteralPath $resolved -Recurse
        }
    }
} finally {
    [Environment]::SetEnvironmentVariable('CARGO_TARGET_X86_64_PC_WINDOWS_MSVC_RUSTFLAGS', $previous, 'Process')
    Pop-Location
}
