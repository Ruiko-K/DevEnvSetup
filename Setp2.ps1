# =====================================
# Dev Environment Installer
# Stage 2
# Windows PowerShell 5.1 Compatible
# 安装开发环境到 D:\Dev 目录结构
# =====================================

$Root = "D:\Dev"
$script:LogFile = $null
$script:WingetExe = $null
$script:EnvBroadcastReady = $false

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

function Normalize-PathText($Path)
{
    if ([string]::IsNullOrWhiteSpace($Path))
    {
        return ""
    }

    return $Path.Trim().TrimEnd("\").ToLowerInvariant()
}

function Set-UserRegistryValue($Name, $Value, $ValueKind = [Microsoft.Win32.RegistryValueKind]::String)
{
    if ([string]::IsNullOrWhiteSpace($Value))
    {
        & reg.exe delete "HKCU\Environment" /v $Name /f | Out-Null
    }
    else
    {
        $KindText = "REG_SZ"

        if ($ValueKind -eq [Microsoft.Win32.RegistryValueKind]::ExpandString)
        {
            $KindText = "REG_EXPAND_SZ"
        }

        & reg.exe add "HKCU\Environment" /v $Name /t $KindText /d $Value /f | Out-Null
    }
}

function Broadcast-EnvironmentChange()
{
    if (-not $script:EnvBroadcastReady)
    {
        Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class CodexEnvBroadcast {
    [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
    public static extern IntPtr SendMessageTimeout(
        IntPtr hWnd,
        uint Msg,
        UIntPtr wParam,
        string lParam,
        uint fuFlags,
        uint uTimeout,
        out UIntPtr lpdwResult
    );
}
"@
        $script:EnvBroadcastReady = $true
    }

    $HWND_BROADCAST = [IntPtr]0xffff
    $WM_SETTINGCHANGE = 0x001A
    $SMTO_ABORTIFHUNG = 0x0002
    $Result = [UIntPtr]::Zero

    [CodexEnvBroadcast]::SendMessageTimeout(
        $HWND_BROADCAST,
        $WM_SETTINGCHANGE,
        [UIntPtr]::Zero,
        "Environment",
        $SMTO_ABORTIFHUNG,
        5000,
        [ref]$Result
    ) | Out-Null
}

function SetUserEnv($Name, $Value)
{
    Set-UserRegistryValue $Name $Value
    [Environment]::SetEnvironmentVariable($Name, $Value, "User")
    Set-Item -Path ("Env:" + $Name) -Value $Value
    Broadcast-EnvironmentChange
    Write-Host "$Name=$Value"
}

function Initialize-Log()
{
    $LogDir = Join-Path $Root "Logs"
    Ensure-Directory $LogDir

    $TimeText = Get-Date -Format "yyyyMMdd-HHmmss"
    $script:LogFile = Join-Path $LogDir ("Setp2-" + $TimeText + ".log")

    Start-Transcript `
    -Path $script:LogFile `
    -Append | Out-Null

    Write-Host "[OK] 日志文件 -> $script:LogFile"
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

function Refresh-ProcessPath()
{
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

function Ensure-UserPathEntry($Entry)
{
    if ([string]::IsNullOrWhiteSpace($Entry))
    {
        return
    }

    if (!(Test-Path -LiteralPath $Entry))
    {
        return
    }

    $Current = [Environment]::GetEnvironmentVariable("Path", "User")
    $Parts = @()

    if (![string]::IsNullOrWhiteSpace($Current))
    {
        $Parts = $Current -split ";" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    }

    $Target = Normalize-PathText $Entry
    $Exists = $false

    foreach ($Part in $Parts)
    {
        if ((Normalize-PathText $Part) -eq $Target)
        {
            $Exists = $true
            break
        }
    }

    if (-not $Exists)
    {
        $NewParts = @($Parts) + @($Entry)
        $NewParts = $NewParts | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        $NewPath = $NewParts -join ";"
        Set-UserRegistryValue "Path" $NewPath ([Microsoft.Win32.RegistryValueKind]::ExpandString)
        [Environment]::SetEnvironmentVariable("Path", $NewPath, "User")
        Refresh-ProcessPath
        Broadcast-EnvironmentChange
        Write-Host "[OK] 已加入 PATH -> $Entry"
    }
}

function Initialize-DevLayout()
{
    WriteTitle "初始化安装目录"

    $Folders = @(
        "$Root",
        "$Root\SDK\Java",
        "$Root\SDK\DotNet",
        "$Root\SDK\Node",
        "$Root\SDK\Python",
        "$Root\Tools\Maven",
        "$Root\Tools\Gradle",
        "$Root\Tools\Git",
        "$Root\Projects",
        "$Root\Repo"
    )

    foreach ($Folder in $Folders)
    {
        Ensure-Directory $Folder
    }

    SetUserEnv "DEV_HOME" "D:\Dev"
}

function Show-DirectoryStrategy()
{
    WriteTitle "Step2 安装目录规划"
    Write-Host "1. Git                     -> D:\Dev\Tools\Git"
    Write-Host "2. Microsoft OpenJDK 17   -> D:\Dev\SDK\Java"
    Write-Host "3. Maven                   -> D:\Dev\Tools\Maven"
    Write-Host "4. Gradle                  -> D:\Dev\Tools\Gradle"
    Write-Host "5. Node.js (LTS)           -> D:\Dev\SDK\Node"
    Write-Host "6. Python 3.12             -> D:\Dev\SDK\Python"
    Write-Host "7. .NET SDK 8              -> D:\Dev\SDK\DotNet"
}

function Test-Tool($CommandName)
{
    return ($null -ne (Get-Command $CommandName -ErrorAction SilentlyContinue))
}

function Get-ExistingCommandPath($CommandName)
{
    $Command = Get-Command $CommandName -ErrorAction SilentlyContinue | Select-Object -First 1

    if ($null -eq $Command)
    {
        return $null
    }

    if ($Command.Path)
    {
        return $Command.Path
    }

    return $Command.Source
}

function Get-SearchNames($Key)
{
    switch ($Key)
    {
        "Git"    { return @("git.exe", "git.cmd") }
        "Java"   { return @("java.exe") }
        "Maven"  { return @("mvn.cmd", "mvn.exe") }
        "Gradle" { return @("gradle.bat", "gradle.exe") }
        "Node"   { return @("node.exe") }
        "Python" { return @("python.exe") }
        "DotNet" { return @("dotnet.exe") }
        default   { return @() }
    }
}

function Find-ToolExecutable($Key, $SearchRoot)
{
    if ([string]::IsNullOrWhiteSpace($SearchRoot))
    {
        return $null
    }

    if (!(Test-Path -LiteralPath $SearchRoot))
    {
        return $null
    }

    $Names = Get-SearchNames $Key

    if ($Names.Count -eq 0)
    {
        return $null
    }

    $Found = Get-ChildItem `
    -LiteralPath $SearchRoot `
    -Recurse `
    -File `
    -ErrorAction SilentlyContinue | Where-Object { $Names -contains $_.Name } | Select-Object -First 1

    if ($null -eq $Found)
    {
        return $null
    }

    return $Found.FullName
}

function Test-InstalledAtTarget($Item)
{
    return ($null -ne (Find-ToolExecutable $Item.Key $Item.InstallDir))
}

function Get-ToolHome($Key, $ExecutablePath)
{
    if ([string]::IsNullOrWhiteSpace($ExecutablePath))
    {
        return $null
    }

    $ExecutableDir = Split-Path -Parent $ExecutablePath
    $Leaf = Split-Path -Leaf $ExecutableDir

    switch ($Key)
    {
        "Git"
        {
            if ($Leaf -in @("cmd", "bin"))
            {
                return (Split-Path -Parent $ExecutableDir)
            }

            return $ExecutableDir
        }

        "Java"
        {
            if ($Leaf -eq "bin")
            {
                return (Split-Path -Parent $ExecutableDir)
            }

            return $ExecutableDir
        }

        "Maven"
        {
            if ($Leaf -eq "bin")
            {
                return (Split-Path -Parent $ExecutableDir)
            }

            return $ExecutableDir
        }

        "Gradle"
        {
            if ($Leaf -eq "bin")
            {
                return (Split-Path -Parent $ExecutableDir)
            }

            return $ExecutableDir
        }

        "Node"   { return $ExecutableDir }
        "Python" { return $ExecutableDir }
        "DotNet" { return $ExecutableDir }
        default   { return $ExecutableDir }
    }
}

function Configure-InstalledTool($Item)
{
    $ExecutablePath = Find-ToolExecutable $Item.Key $Item.InstallDir

    if ($null -eq $ExecutablePath)
    {
        return
    }

    $ToolHome = Get-ToolHome $Item.Key $ExecutablePath

    switch ($Item.Key)
    {
        "Git"
        {
            $CmdPath = Join-Path $ToolHome "cmd"
            $BinPath = Join-Path $ToolHome "bin"
            Ensure-UserPathEntry $CmdPath
            Ensure-UserPathEntry $BinPath
        }

        "Java"
        {
            SetUserEnv "JAVA_HOME" $ToolHome
            Ensure-UserPathEntry (Join-Path $ToolHome "bin")
        }

        "Maven"
        {
            SetUserEnv "MAVEN_HOME" $ToolHome
            SetUserEnv "M2_HOME" $ToolHome
            Ensure-UserPathEntry (Join-Path $ToolHome "bin")
        }

        "Gradle"
        {
            SetUserEnv "GRADLE_HOME" $ToolHome
            Ensure-UserPathEntry (Join-Path $ToolHome "bin")
        }

        "Node"
        {
            SetUserEnv "NODE_HOME" $ToolHome
            Ensure-UserPathEntry $ToolHome
        }

        "Python"
        {
            SetUserEnv "PYTHON_HOME" $ToolHome
            Ensure-UserPathEntry $ToolHome
            Ensure-UserPathEntry (Join-Path $ToolHome "Scripts")
        }

        "DotNet"
        {
            SetUserEnv "DOTNET_ROOT" $ToolHome
            Ensure-UserPathEntry $ToolHome
        }
    }
}

function Show-Menu($Items)
{
    WriteTitle "请选择要安装的开发环境或工具"

    foreach ($Item in $Items)
    {
        Write-Host ("{0}. {1}" -f $Item.No, $Item.Name)
    }

    Write-Host "A. 全部安装"
    Write-Host "Q. 退出"
    Write-Host ""
    Write-Host "输入示例: 1,2,5"
}

function Parse-Selection($RawInput, $Items)
{
    if ([string]::IsNullOrWhiteSpace($RawInput))
    {
        return @()
    }

    $Text = $RawInput.Trim().ToUpper()

    if ($Text -eq "A")
    {
        return $Items
    }

    if ($Text -eq "Q")
    {
        return $null
    }

    $Tokens = $Text -split "[,\s]+"
    $Selected = @()

    foreach ($Token in $Tokens)
    {
        if ([string]::IsNullOrWhiteSpace($Token))
        {
            continue
        }

        $Number = 0
        if (-not [int]::TryParse($Token, [ref]$Number))
        {
            Write-Host "[WARN] 无效输入: $Token"
            continue
        }

        $MatchedItem = $Items | Where-Object { $_.No -eq $Number } | Select-Object -First 1

        if ($null -eq $MatchedItem)
        {
            Write-Host "[WARN] 无效编号: $Token"
            continue
        }

        if ($Selected.Key -notcontains $MatchedItem.Key)
        {
            $Selected += $MatchedItem
        }
    }

    return $Selected
}

function Ensure-Dependency($SelectedItems, $AllItems)
{
    $NeedJava = $false

    foreach ($Item in $SelectedItems)
    {
        if ($Item.Key -in @("Maven", "Gradle"))
        {
            $NeedJava = $true
        }
    }

    if ($NeedJava -and ($SelectedItems.Key -notcontains "Java"))
    {
        $JavaItem = $AllItems | Where-Object { $_.Key -eq "Java" } | Select-Object -First 1

        if (($null -ne $JavaItem) -and !(Test-InstalledAtTarget $JavaItem))
        {
            Write-Host "[INFO] 检测到 Maven / Gradle 依赖 Java，已自动加入 OpenJDK 安装"
            $SelectedItems += $JavaItem
        }
    }

    return $SelectedItems
}

function Install-WingetPackage($Item)
{
    $Result = [pscustomobject]@{
        Key                   = $Item.Key
        Name                  = $Item.Name
        ExitCode              = $null
        Available             = $false
        ExistingOutsideTarget = $false
    }

    if (Test-InstalledAtTarget $Item)
    {
        Write-Host "[SKIP] $($Item.Name) 已存在目标目录 -> $($Item.InstallDir)"
        $Result.Available = $true
        return $Result
    }

    $ExistingPath = Get-ExistingCommandPath $Item.Command

    if (($null -ne $ExistingPath) -and ((Normalize-PathText $ExistingPath) -notlike ((Normalize-PathText $Item.InstallDir) + "*")))
    {
        $Result.ExistingOutsideTarget = $true
        Write-Host "[INFO] 检测到 $($Item.Name) 已安装在其它位置: $ExistingPath"
        Write-Host "[INFO] 脚本会尝试安装到目标目录；如安装器拒绝，请先卸载旧版本后重试。"
    }

    Write-Host ""
    Write-Host ("[INSTALL] {0} -> {1}" -f $Item.Name, $Item.InstallDir)

    Ensure-Directory $Item.InstallDir

    $WingetArgs = @(
        "install",
        "--id", $Item.Id,
        "-e",
        "-h",
        "--accept-package-agreements",
        "--accept-source-agreements"
    )

    if ($Item.Scope)
    {
        $WingetArgs += @("--scope", $Item.Scope)
    }

    if ($Item.Location)
    {
        $WingetArgs += @("--location", $Item.Location)
    }

    if ($Item.Custom)
    {
        $WingetArgs += @("--custom", $Item.Custom)
    }

    if ($Item.Override)
    {
        $WingetArgs += @("--override", $Item.Override)
    }

    & $script:WingetExe @WingetArgs

    $Result.ExitCode = $LASTEXITCODE

    Refresh-ProcessPath
    Configure-InstalledTool $Item

    if (Test-InstalledAtTarget $Item)
    {
        $Result.Available = $true
        Write-Host ("[OK] {0} 已安装到目标目录" -f $Item.Name)
    }
    elseif ($Result.ExitCode -eq 0)
    {
        Write-Host ("[WAIT] {0} 安装命令已完成，但暂未在目标目录中发现可执行文件" -f $Item.Name)
    }
    else
    {
        Write-Host ("[WARN] {0} 安装返回码: {1}" -f $Item.Name, $Result.ExitCode)
    }

    return $Result
}

function Install-DotNetByScript($Item)
{
    $Result = [pscustomobject]@{
        Key                   = $Item.Key
        Name                  = $Item.Name
        ExitCode              = $null
        Available             = $false
        ExistingOutsideTarget = $false
    }

    if (Test-InstalledAtTarget $Item)
    {
        Write-Host "[SKIP] $($Item.Name) 已存在目标目录 -> $($Item.InstallDir)"
        $Result.Available = $true
        return $Result
    }

    $ExistingPath = Get-ExistingCommandPath $Item.Command

    if (($null -ne $ExistingPath) -and ((Normalize-PathText $ExistingPath) -notlike ((Normalize-PathText $Item.InstallDir) + "*")))
    {
        $Result.ExistingOutsideTarget = $true
        Write-Host "[INFO] 检测到 .NET 已安装在其它位置: $ExistingPath"
        Write-Host "[INFO] 脚本将额外安装一份到 D:\Dev\SDK\DotNet，并配置 DOTNET_ROOT。"
    }

    Write-Host ""
    Write-Host ("[INSTALL] {0} -> {1}" -f $Item.Name, $Item.InstallDir)

    Ensure-Directory $Item.InstallDir

    $DotNetInstallScript = Join-Path $env:TEMP "dotnet-install.ps1"

    Invoke-WebRequest `
    -Uri "https://dot.net/v1/dotnet-install.ps1" `
    -OutFile $DotNetInstallScript `
    -UseBasicParsing

    powershell `
    -NoProfile `
    -ExecutionPolicy Bypass `
    -File $DotNetInstallScript `
    -Channel "8.0" `
    -InstallDir $Item.InstallDir `
    -NoPath

    $Result.ExitCode = $LASTEXITCODE

    Refresh-ProcessPath
    Configure-InstalledTool $Item

    if (Test-InstalledAtTarget $Item)
    {
        $Result.Available = $true
        Write-Host ("[OK] {0} 已安装到目标目录" -f $Item.Name)
    }
    elseif ($Result.ExitCode -eq 0)
    {
        Write-Host ("[WAIT] {0} 安装命令已完成，但暂未在目标目录中发现 dotnet.exe" -f $Item.Name)
    }
    else
    {
        Write-Host ("[WARN] {0} 安装返回码: {1}" -f $Item.Name, $Result.ExitCode)
    }

    return $Result
}

function Install-JavaByZip($Item)
{
    $Result = [pscustomobject]@{
        Key                   = $Item.Key
        Name                  = $Item.Name
        ExitCode              = $null
        Available             = $false
        ExistingOutsideTarget = $false
    }

    if (Test-InstalledAtTarget $Item)
    {
        Write-Host "[SKIP] $($Item.Name) 已存在目标目录 -> $($Item.InstallDir)"
        $Result.Available = $true
        return $Result
    }

    Write-Host ""
    Write-Host ("[INSTALL] {0} -> {1}" -f $Item.Name, $Item.InstallDir)

    Ensure-Directory $Item.InstallDir

    Get-ChildItem `
    -LiteralPath $Item.InstallDir `
    -Force `
    -ErrorAction SilentlyContinue | Remove-Item `
    -Recurse `
    -Force `
    -ErrorAction SilentlyContinue

    $ZipFile = Join-Path $env:TEMP "microsoft-openjdk-17-windows-x64.zip"

    Invoke-WebRequest `
    -Uri $Item.DownloadUrl `
    -OutFile $ZipFile `
    -UseBasicParsing

    Expand-Archive `
    -LiteralPath $ZipFile `
    -DestinationPath $Item.InstallDir `
    -Force

    $Result.ExitCode = 0

    Refresh-ProcessPath
    Configure-InstalledTool $Item

    if (Test-InstalledAtTarget $Item)
    {
        $Result.Available = $true
        Write-Host ("[OK] {0} 已安装到目标目录" -f $Item.Name)
    }
    else
    {
        $Result.ExitCode = 1
        Write-Host ("[WARN] {0} 解压完成，但目标目录中未发现 java.exe" -f $Item.Name)
    }

    return $Result
}

function Get-NodeLtsZipUrl()
{
    $NodeReleases = Invoke-RestMethod `
    -Uri "https://nodejs.org/dist/index.json" `
    -Method Get

    foreach ($Release in $NodeReleases)
    {
        if ($Release.lts -and ($Release.files -contains "win-x64-zip"))
        {
            return ("https://nodejs.org/dist/{0}/node-{0}-win-x64.zip" -f $Release.version)
        }
    }

    throw "Unable to resolve Node.js LTS zip url."
}

function Get-MavenZipUrl()
{
    $Response = Invoke-WebRequest `
    -Uri "https://maven.apache.org/download.cgi" `
    -UseBasicParsing

    if ($Response.Content -match 'Current Maven ([0-9.]+)')
    {
        $Version = $Matches[1]
        return ("https://dlcdn.apache.org/maven/maven-3/{0}/binaries/apache-maven-{0}-bin.zip" -f $Version)
    }

    throw "Unable to resolve Maven zip url."
}

function Get-GradleZipUrl()
{
    $Current = Invoke-RestMethod `
    -Uri "https://services.gradle.org/versions/current" `
    -Method Get

    if ($null -ne $Current.downloadUrl)
    {
        return $Current.downloadUrl
    }

    throw "Unable to resolve Gradle zip url."
}

function Resolve-ArchiveDownloadUrl($Item)
{
    if ($Item.DownloadUrl)
    {
        return $Item.DownloadUrl
    }

    switch ($Item.Key)
    {
        "Node"   { return (Get-NodeLtsZipUrl) }
        "Maven"  { return (Get-MavenZipUrl) }
        "Gradle" { return (Get-GradleZipUrl) }
        default  { throw ("No archive resolver for " + $Item.Key) }
    }
}

function Install-ArchivePackage($Item)
{
    $Result = [pscustomobject]@{
        Key                   = $Item.Key
        Name                  = $Item.Name
        ExitCode              = $null
        Available             = $false
        ExistingOutsideTarget = $false
    }

    if (Test-InstalledAtTarget $Item)
    {
        Write-Host "[SKIP] $($Item.Name) 已存在目标目录 -> $($Item.InstallDir)"
        $Result.Available = $true
        return $Result
    }

    Write-Host ""
    Write-Host ("[INSTALL] {0} -> {1}" -f $Item.Name, $Item.InstallDir)

    Ensure-Directory $Item.InstallDir

    Get-ChildItem `
    -LiteralPath $Item.InstallDir `
    -Force `
    -ErrorAction SilentlyContinue | Remove-Item `
    -Recurse `
    -Force `
    -ErrorAction SilentlyContinue

    $Url = Resolve-ArchiveDownloadUrl $Item
    $ZipFile = Join-Path $env:TEMP ($Item.Key.ToLowerInvariant() + "-package.zip")

    Write-Host ("[INFO] Download -> {0}" -f $Url)

    Invoke-WebRequest `
    -Uri $Url `
    -OutFile $ZipFile `
    -UseBasicParsing

    Expand-Archive `
    -LiteralPath $ZipFile `
    -DestinationPath $Item.InstallDir `
    -Force

    $Result.ExitCode = 0

    Refresh-ProcessPath
    Configure-InstalledTool $Item

    if (Test-InstalledAtTarget $Item)
    {
        $Result.Available = $true
        Write-Host ("[OK] {0} 已安装到目标目录" -f $Item.Name)
    }
    else
    {
        $Result.ExitCode = 1
        Write-Host ("[WARN] {0} 解压完成，但目标目录中未发现可执行文件" -f $Item.Name)
    }

    return $Result
}

function Install-Item($Item)
{
    switch ($Item.Method)
    {
        "archive-zip"   { return (Install-ArchivePackage $Item) }
        "java-zip"      { return (Install-JavaByZip $Item) }
        "dotnet-script" { return (Install-DotNetByScript $Item) }
        default          { return (Install-WingetPackage $Item) }
    }
}

function Show-Summary($SelectedItems, $Results)
{
    WriteTitle "安装结果汇总"

    foreach ($Item in $SelectedItems)
    {
        $InstalledAtTarget = Test-InstalledAtTarget $Item
        $Result = $Results | Where-Object { $_.Key -eq $Item.Key } | Select-Object -First 1

        if ($InstalledAtTarget)
        {
            Write-Host ("[OK]   {0} -> {1}" -f $Item.Name, $Item.InstallDir)
        }
        elseif (($null -ne $Result) -and ($Result.ExitCode -eq 0))
        {
            Write-Host ("[WAIT] {0} -> {1}" -f $Item.Name, $Item.InstallDir)
        }
        else
        {
            Write-Host ("[MISS] {0} -> {1}" -f $Item.Name, $Item.InstallDir)
        }
    }
}

$InstallItems = @(
    [pscustomobject]@{ No = 1; Key = "Git";    Name = "Git";                    Command = "git";    Id = "Git.Git";              Method = "winget";        InstallDir = "D:\Dev\Tools\Git";    Location = $null;                Scope = "machine"; Custom = $null; Override = '/VERYSILENT /NORESTART /DIR="D:\Dev\Tools\Git"' },
    [pscustomobject]@{ No = 2; Key = "Java";   Name = "Microsoft OpenJDK 17";   Command = "java";   Id = "Microsoft.OpenJDK.17"; Method = "java-zip";      InstallDir = "D:\Dev\SDK\Java";     Location = $null;                Scope = $null;      Custom = $null; Override = $null; DownloadUrl = "https://aka.ms/download-jdk/microsoft-jdk-17-windows-x64.zip" },
    [pscustomobject]@{ No = 3; Key = "Maven";  Name = "Maven";                  Command = "mvn";    Id = "Apache.Maven";         Method = "archive-zip";   InstallDir = "D:\Dev\Tools\Maven";  Location = $null;                Scope = $null;      Custom = $null; Override = $null; DownloadUrl = $null },
    [pscustomobject]@{ No = 4; Key = "Gradle"; Name = "Gradle";                 Command = "gradle"; Id = "Gradle.Gradle";        Method = "archive-zip";   InstallDir = "D:\Dev\Tools\Gradle"; Location = $null;                Scope = $null;      Custom = $null; Override = $null; DownloadUrl = $null },
    [pscustomobject]@{ No = 5; Key = "Node";   Name = "Node.js (LTS)";          Command = "node";   Id = "OpenJS.NodeJS.LTS";    Method = "archive-zip";   InstallDir = "D:\Dev\SDK\Node";     Location = $null;                Scope = $null;      Custom = $null; Override = $null; DownloadUrl = $null },
    [pscustomobject]@{ No = 6; Key = "Python"; Name = "Python 3.12";            Command = "python"; Id = "Python.Python.3.12";   Method = "winget";        InstallDir = "D:\Dev\SDK\Python";   Location = $null;                Scope = "machine"; Custom = $null; Override = '/quiet InstallAllUsers=1 TargetDir="D:\Dev\SDK\Python" PrependPath=0 Include_launcher=0 Include_test=0' },
    [pscustomobject]@{ No = 7; Key = "DotNet"; Name = ".NET SDK 8";             Command = "dotnet"; Id = $null;                   Method = "dotnet-script"; InstallDir = "D:\Dev\SDK\DotNet";   Location = $null;                Scope = $null;      Custom = $null; Override = $null }
)

try
{
    Initialize-Log

    $script:WingetExe = Resolve-WingetPath

    if ([string]::IsNullOrWhiteSpace($script:WingetExe))
    {
        Write-Host "未检测到 winget 可执行文件，无法继续自动安装。"
        Write-Host "请先安装 App Installer（winget），然后重新执行本脚本。"
        pause
        exit
    }

    Write-Host "[OK] winget 路径 -> $script:WingetExe"
    Write-Host ""
    Write-Host "开发环境自动安装脚本"
    Write-Host "本脚本负责把开发环境安装到 D:\Dev 目录结构。"
    Write-Host "建议使用管理员身份运行 PowerShell，以减少安装时的权限问题。"

    Initialize-DevLayout
    Show-DirectoryStrategy
    Show-Menu $InstallItems

    $RawSelection = Read-Host "请输入编号"
    $SelectedItems = Parse-Selection $RawSelection $InstallItems

    if ($null -eq $SelectedItems)
    {
        Write-Host "已退出。"
        exit
    }

    if ($SelectedItems.Count -eq 0)
    {
        Write-Host "未选择任何项目，脚本结束。"
        pause
        exit
    }

    $SelectedItems = Ensure-Dependency $SelectedItems $InstallItems
    $SelectedItems = $SelectedItems | Sort-Object No -Unique

    $Results = @()

    foreach ($Item in $SelectedItems)
    {
        $InstallResult = Install-Item $Item
        $Results += $InstallResult
        Configure-InstalledTool $Item
    }

    Refresh-ProcessPath
    Show-Summary $SelectedItems $Results

    Write-Host ""
    WriteLine
    Write-Host "处理完成"
    Write-Host "如果某项之前已安装在 C 盘，安装器可能拒绝迁移。此时请先卸载旧版本，再运行本脚本。"
    Write-Host "如果某项显示 WAIT，请关闭并重新打开 PowerShell 后再验证。"
    Write-Host "本次日志文件: $script:LogFile"
    WriteLine

    pause
}
finally
{
    Close-Log
}
