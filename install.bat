<# :
@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "iex (Get-Content -LiteralPath '%~f0' -Raw)"
exit /b
#>

# The polyglot header above acts like a shebang, handing execution to PowerShell when run as a batch file

$ErrorActionPreference = 'Stop'

$ReleaseApi = 'https://api.github.com/repos/hlaueriksson/Community.PowerToys.Run.Plugin.Install/releases/latest'
$PluginName = 'Install'

function Find-PowerToys {
    $pluginsDir = "$env:LOCALAPPDATA\Microsoft\PowerToys\PowerToys Run\Plugins"

    if (-not (Test-Path $pluginsDir -PathType Container)) { 
        throw 'PowerToys not found' 
    }
    return $pluginsDir
}

function Save-Release($Destination) {

    $osArch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture
    $arch = if ($osArch -eq 'Arm64') { 'arm64' } else { 'x64' }

    $release = Invoke-RestMethod -Uri $ReleaseApi
    $asset = $release.assets |
        Where-Object { $_.name -like "*$arch*.zip" } |
        Select-Object -First 1
    if (-not $asset) { throw 'Zip not downloaded.' }

    Write-Host "Downloading $($asset.name)..."
    $filePath = Join-Path $Destination $asset.name
    Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $filePath -UseBasicParsing

    return $filePath
}

function Expand-Release($Archive, $Destination) {
    Write-Host 'Extracting zip...'
    Expand-Archive -Path $Archive -DestinationPath $Destination
}

function Copy-Plugin($Source, $Destination) {
    if (Test-Path $Destination) { 
        throw 'Plugin already exists.' 
    }
    Copy-Item -Path $Source -Destination $Destination -Recurse
}

function Restart-PowerToys {
    Write-Host 'Restarting powertoys...'
    $powertoys = (Get-Process PowerToys).Path

    if (-not $powertoys) {
        Write-Host 'PowerToys is not running.'
        return
    }

    Stop-Process -Name PowerToys -Force 
    Start-Sleep -Seconds 2
    Start-Process -FilePath $powertoys
}

function Use-TemporaryDirectory($Action) {
    # In PowerShell 7.3+ we could've used CreateTempSubdirectory

    $tempDir = Join-Path $env:TEMP ([IO.Path]::GetRandomFileName())
    New-Item -ItemType Directory -Path $tempDir | Out-Null

    try {
        & $Action $tempDir
    }
    finally {
        Remove-Item $tempDir -Recurse -Force
    }
}

function Main {
    try {
        $pluginsDir = Find-PowerToys

        Use-TemporaryDirectory {
            param($tempDir)

            $archive = Save-Release -Destination $tempDir
            Expand-Release -Archive $archive -Destination $tempDir
            Copy-Plugin -Source (Join-Path $tempDir $PluginName) -Destination (Join-Path $pluginsDir $PluginName)
        }

        Restart-PowerToys
        Write-Host 'Install complete!'
    }
    catch {
        Write-Host  "Error: $($_.Exception.Message)"
        Write-Host  "Installation failed."
    }

    Read-Host "Press Enter to exit"
}

Main

