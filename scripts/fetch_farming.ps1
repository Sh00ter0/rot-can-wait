# Run in a temporary directory, never in the game installation.
param([Parameter(Mandatory)][string]$WorkDir)
$ErrorActionPreference = 'Stop'
$root = (New-Item -ItemType Directory -Force -Path $WorkDir).FullName
$filter = Join-Path $PSScriptRoot '../tests/compatibility/pz-files.txt'
$archive = Join-Path $root 'DepotDownloader.zip'
$url = 'https://github.com/SteamRE/DepotDownloader/releases/download/DepotDownloader_3.4.0/DepotDownloader-windows-x64.zip'
$hash = '41C9E9F0DF54B3AD02E67A11726756E5C73283BD7C2E1B04ACFA5AE4C2ED3767'
$ProgressPreference = 'SilentlyContinue'
if (!(Test-Path -LiteralPath $archive) -or (Get-FileHash $archive).Hash -ne $hash) {
    Invoke-WebRequest -Uri $url -OutFile $archive -TimeoutSec 120
}
if ((Get-FileHash $archive).Hash -ne $hash) { throw 'DepotDownloader SHA-256 mismatch.' }
Expand-Archive -LiteralPath $archive -DestinationPath "$root/tool" -Force
Push-Location $root
try {
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        $log = & ./tool/DepotDownloader.exe -app 380870 -depot 380871 -branch public -filelist $filter -dir ./server -validate
        $code = $LASTEXITCODE
        $manifest = [regex]::Match(($log -join "`n"), '(?im)^Manifest (\d+) \(')
        if ($code -eq 0 -and $manifest.Success -and (Test-Path 'server/media/lua/server/Farming/*.lua')) {
            $id = $manifest.Groups[1].Value
            Set-Content -LiteralPath 'manifest-id.txt' -Value $id -Encoding ascii
            Write-Host "Steam public depot 380871, manifest $id"
            $log | Where-Object { $_ -match '^Total downloaded:' } | Write-Host
            exit 0
        }
        Write-Warning "Steam download attempt $attempt failed (exit $code)."
        if ($attempt -lt 3) { Start-Sleep -Seconds (10 * $attempt) }
    }
    throw 'Steam did not return a usable Farming download. Compatibility is unknown.'
} finally {
    Pop-Location
}
