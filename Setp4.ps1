# =====================================
# Dev Environment Cleanup
# Stage 4
# Windows PowerShell 5.1 Compatible
# Remove Java / Python / .NET / Node / Maven / npm
# =====================================

$Root = "D:\Dev"
$script:LogFile = $null
$script:WingetExe = $null

function WriteLine()
{
    Write-Host "================================"
}

function WriteTitle($Title)
{
    Write-Host ""
    WriteLine
    Write-Host $Title
    WriteLine
}

function Ensure-Directory($Path)
{
    if (!(Test-Path -LiteralPath $Path))
    {
        New-Item `
        -ItemType Directory `
        -Path $Path | Out-Null
    }
}

function Initialize-Log()
{
    $LogDir = Join-Path $Root "Logs"
    Ensure-Directory $LogDir

    $TimeText = Get-Date -Format "yyyyMMdd-HHmmss"
    $script:LogFile = Join-Path $LogDir ("Setp4-" + $TimeText + ".log")

    Start-Transcript `
    -Path $script:LogFile `
    -Append | Out-Null

    Write-Host "[OK] Log file -> $script:LogFile"
}

function Close-Log()
{
    try
    {
        Stop-Transcript | Out-Null
    }
    catch
    {
    }
}

function Resolve-WingetPath()
{
    $WingetCommand = Get-Command winget.exe -ErrorAction SilentlyContinue | Select-Object -First 1

    if ($null -eq $WingetCommand)
    {
        $WingetCommand = Get-Command winget -ErrorAction SilentlyContinue | Select-Object -First 1
    }

    if (($null -ne $WingetCommand) -and $WingetCommand.Path)
    {
        return $WingetCommand.Path
    }

    $FallbackPath = Join-Path $env:LOCALAPPDATA "Microsoft\WindowsApps\winget.exe"

    if (Test-Path -LiteralPath $FallbackPath)
    {
        return $FallbackPath
    }

    return $null
}

function Remove-DirectoryIfExists($Path)
{
    if (Test-Path -LiteralPath $Path)
    {
        Remove-Item `
        -LiteralPath $Path `
        -Recurse `
        -Force `
        -ErrorAction SilentlyContinue

        if (Test-Path -LiteralPath $Path)
        {
            Write-Host "[WARN] Directory not fully removed -> $Path"
        }
        else
        {
            Write-Host "[OK] Removed directory -> $Path"
        }
    }
    else
    {
        Write-Host "[SKIP] Directory not found -> $Path"
    }
}

function Remove-FileIfExists($Path)
{
    if (Test-Path -LiteralPath $Path)
    {
        Remove-Item `
        -LiteralPath $Path `
        -Force `
        -ErrorAction SilentlyContinue

        if (Test-Path -LiteralPath $Path)
        {
            Write-Host "[WARN] File not removed -> $Path"
        }
        else
        {
            Write-Host "[OK] Removed file -> $Path"
        }
    }
    else
    {
        Write-Host "[SKIP] File not found -> $Path"
    }
}

function Remove-EnvVar($Name)
{
    [Environment]::SetEnvironmentVariable($Name, $null, "User")
    [Environment]::SetEnvironmentVariable($Name, $null, "Process")

    try
    {
        [Environment]::SetEnvironmentVariable($Name, $null, "Machine")
    }
    catch
    {
    }

    Remove-Item -Path ("Env:" + $Name) -ErrorAction SilentlyContinue

    $UserValue = [Environment]::GetEnvironmentVariable($Name, "User")
    $MachineValue = [Environment]::GetEnvironmentVariable($Name, "Machine")

    if ([string]::IsNullOrWhiteSpace($UserValue) -and [string]::IsNullOrWhiteSpace($MachineValue))
    {
        Write-Host "[OK] Removed env var -> $Name"
    }
    else
    {
        Write-Host "[WARN] Env var still exists -> $Name"
    }
}

function Normalize-PathText($Path)
{
    if ([string]::IsNullOrWhiteSpace($Path))
    {
        return ""
    }

    return $Path.Trim().TrimEnd("\").ToLowerInvariant()
}

function Remove-PathEntriesByPrefix($Prefixes)
{
    foreach ($Scope in @("User", "Machine"))
    {
        try
        {
            $Current = [Environment]::GetEnvironmentVariable("Path", $Scope)

            if ([string]::IsNullOrWhiteSpace($Current))
            {
                continue
            }

            $Parts = $Current -split ";" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
            $Filtered = @()

            foreach ($Part in $Parts)
            {
                $Remove = $false
                $PartText = Normalize-PathText $Part

                foreach ($Prefix in $Prefixes)
                {
                    $PrefixText = Normalize-PathText $Prefix

                    if ($PartText -like ($PrefixText + "*"))
                    {
                        $Remove = $true
                        break
                    }
                }

                if (-not $Remove)
                {
                    $Filtered += $Part
                }
            }

            $NewPath = $Filtered -join ";"
            [Environment]::SetEnvironmentVariable("Path", $NewPath, $Scope)
        }
        catch
        {
        }
    }

    $MachinePath = [Environment]::GetEnvironmentVariable("Path", "Machine")
    $UserPath = [Environment]::GetEnvironmentVariable("Path", "User")

    if ([string]::IsNullOrWhiteSpace($MachinePath))
    {
        $env:Path = $UserPath
    }
    elseif ([string]::IsNullOrWhiteSpace($UserPath))
    {
        $env:Path = $MachinePath
    }
    else
    {
        $env:Path = $MachinePath + ";" + $UserPath
    }

    Write-Host "[OK] Cleaned PATH entries"
}

function Invoke-WingetUninstall($DisplayName, $PackageId)
{
    if ([string]::IsNullOrWhiteSpace($script:WingetExe))
    {
        Write-Host "[SKIP] winget not found -> $DisplayName"
        return
    }

    Write-Host "[UNINSTALL] $DisplayName"

    $Args = @(
        "uninstall",
        "--id", $PackageId,
        "-e",
        "-h",
        "--accept-source-agreements"
    )

    & $script:WingetExe @Args

    $ExitCode = $LASTEXITCODE

    if ($ExitCode -eq 0)
    {
        Write-Host "[OK] Uninstall command finished -> $DisplayName"
    }
    else
    {
        Write-Host "[WARN] Uninstall exit code -> $DisplayName : $ExitCode"
    }
}

function Get-UninstallEntries($NamePatterns)
{
    $RegistryPaths = @(
        "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
        "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
    )

    $Entries = @()

    foreach ($RegistryPath in $RegistryPaths)
    {
        $Items = Get-ItemProperty $RegistryPath -ErrorAction SilentlyContinue

        foreach ($Item in $Items)
        {
            if ([string]::IsNullOrWhiteSpace($Item.DisplayName))
            {
                continue
            }

            foreach ($Pattern in $NamePatterns)
            {
                if ($Item.DisplayName -match $Pattern)
                {
                    $Entries += $Item
                    break
                }
            }
        }
    }

    return $Entries
}

function Invoke-RegistryUninstall($Entry)
{
    if ($null -eq $Entry)
    {
        return
    }

    $DisplayName = $Entry.DisplayName
    Write-Host "[UNINSTALL-REG] $DisplayName"

    $ProductCode = $null
    if ($Entry.PSChildName -match '^\{[A-F0-9\-]+\}$')
    {
        $ProductCode = $Entry.PSChildName
    }

    if ($ProductCode)
    {
        $Process = Start-Process `
        -FilePath "msiexec.exe" `
        -ArgumentList @("/x", $ProductCode, "/qn", "/norestart") `
        -Wait `
        -PassThru `
        -WindowStyle Hidden

        if ($Process.ExitCode -eq 0)
        {
            Write-Host "[OK] Registry uninstall finished -> $DisplayName"
        }
        else
        {
            Write-Host "[WARN] Registry uninstall exit code -> $DisplayName : $($Process.ExitCode)"
        }

        return
    }

    if (-not [string]::IsNullOrWhiteSpace($Entry.QuietUninstallString))
    {
        cmd /c $Entry.QuietUninstallString
        Write-Host "[INFO] Quiet uninstall executed -> $DisplayName"
        return
    }

    if (-not [string]::IsNullOrWhiteSpace($Entry.UninstallString))
    {
        $Command = $Entry.UninstallString

        if ($Command -match 'MsiExec\.exe\s+/I(\{[A-F0-9\-]+\})')
        {
            $Code = $Matches[1]
            $Process = Start-Process `
            -FilePath "msiexec.exe" `
            -ArgumentList @("/x", $Code, "/qn", "/norestart") `
            -Wait `
            -PassThru `
            -WindowStyle Hidden

            if ($Process.ExitCode -eq 0)
            {
                Write-Host "[OK] MSI uninstall finished -> $DisplayName"
            }
            else
            {
                Write-Host "[WARN] MSI uninstall exit code -> $DisplayName : $($Process.ExitCode)"
            }

            return
        }

        cmd /c $Command
        Write-Host "[INFO] Uninstall command executed -> $DisplayName"
    }
}

function Clear-NpmConfig()
{
    WriteTitle "Clean npm config"

    if (Get-Command npm -ErrorAction SilentlyContinue)
    {
        npm config delete prefix | Out-Null
        npm config delete cache | Out-Null
        npm config delete registry | Out-Null
        npm config delete disturl | Out-Null
        Write-Host "[OK] npm config cleaned"
    }
    else
    {
        Write-Host "[SKIP] npm not available"
    }

    Remove-FileIfExists (Join-Path $HOME ".npmrc")
}

function Clear-MavenConfig()
{
    WriteTitle "Clean Maven config"
    Remove-FileIfExists (Join-Path $HOME ".m2\settings.xml")
}

function Clear-PythonConfig()
{
    WriteTitle "Clean Python config"
    Remove-FileIfExists (Join-Path $HOME "pip\pip.ini")
}

function Clear-Installations()
{
    WriteTitle "Run package uninstall"

    Invoke-WingetUninstall "Microsoft OpenJDK 17" "Microsoft.OpenJDK.17"
    Invoke-WingetUninstall "Temurin 17 JDK" "EclipseAdoptium.Temurin.17.JDK"
    Invoke-WingetUninstall "Python 3.12" "Python.Python.3.12"
    Invoke-WingetUninstall "Node.js (LTS)" "OpenJS.NodeJS.LTS"
    Invoke-WingetUninstall "Maven" "Apache.Maven"
    Invoke-WingetUninstall ".NET SDK 8 (winget)" "Microsoft.DotNet.SDK.8"

    $JavaEntries = Get-UninstallEntries @("OpenJDK", "Temurin", "Java", "jdk")

    foreach ($JavaEntry in $JavaEntries)
    {
        Invoke-RegistryUninstall $JavaEntry
    }
}

function Remove-InstalledFolders()
{
    WriteTitle "Remove install folders"

    Remove-DirectoryIfExists "D:\Dev\SDK\Java"
    Remove-DirectoryIfExists "D:\Dev\SDK\Python"
    Remove-DirectoryIfExists "D:\Dev\SDK\DotNet"
    Remove-DirectoryIfExists "D:\Dev\SDK\Node"
    Remove-DirectoryIfExists "D:\Dev\Tools\Maven"
    Remove-DirectoryIfExists "D:\Dev\Cache\npm"
    Remove-DirectoryIfExists "D:\Dev\Cache\npm-cache"
}

function Clear-Environment()
{
    WriteTitle "Remove env vars and PATH"

    Remove-EnvVar "JAVA_HOME"
    Remove-EnvVar "JDK_HOME"
    Remove-EnvVar "PYTHON_HOME"
    Remove-EnvVar "DOTNET_ROOT"
    Remove-EnvVar "NODE_HOME"
    Remove-EnvVar "MAVEN_HOME"
    Remove-EnvVar "M2_HOME"

    $PathPrefixes = @(
        "D:\Dev\SDK\Java",
        "D:\Dev\SDK\Python",
        "D:\Dev\SDK\DotNet",
        "D:\Dev\SDK\Node",
        "D:\Dev\Tools\Maven",
        "D:\Dev\Cache\npm",
        "C:\Program Files\Microsoft\jdk",
        "C:\Program Files\Eclipse Adoptium",
        "C:\Program Files\Java"
    )

    Remove-PathEntriesByPrefix $PathPrefixes
}

function Show-Summary()
{
    WriteTitle "Step4 done"
    Write-Host "Processed items:"
    Write-Host "- Java / Python / .NET / Node / Maven / npm"
    Write-Host "- Install folders"
    Write-Host "- Env vars and PATH"
    Write-Host "- Maven / npm / pip user config"
    Write-Host ""
    Write-Host "Log file: $script:LogFile"
}

try
{
    Initialize-Log
    $script:WingetExe = Resolve-WingetPath

    Write-Host ""
    Write-Host "Dev environment cleanup script"
    Write-Host "This script removes Java, Python, .NET, Node, Maven, npm and related env vars."

    if ([string]::IsNullOrWhiteSpace($script:WingetExe))
    {
        Write-Host "[WARN] winget not found. Folder and env cleanup will continue, package uninstall will be skipped."
    }
    else
    {
        Write-Host "[OK] winget path -> $script:WingetExe"
    }

    Clear-NpmConfig
    Clear-MavenConfig
    Clear-PythonConfig
    Clear-Installations
    Remove-InstalledFolders
    Clear-Environment
    Show-Summary

    Write-Host ""
    WriteLine
    Write-Host "Done"
    Write-Host "Please reopen PowerShell and verify the commands and env vars are gone."
    WriteLine

    pause
}
finally
{
    Close-Log
}
