# =====================================
# Dev Machine Bootstrap
# Stage 1
# Windows PowerShell 5.1 Compatible
# 初始化开发目录和基础环境变量
# =====================================

$Root = "D:\Dev"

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

function SetUserEnv($Name, $Value)
{
    [Environment]::SetEnvironmentVariable($Name, $Value, "User")
    [Environment]::SetEnvironmentVariable($Name, $Value, "Process")
    Set-Item -Path ("Env:" + $Name) -Value $Value
    Write-Host "$Name=$Value"
}

function Initialize-DevLayout()
{
    WriteTitle "初始化开发目录"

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
        "$Root\Repo",
        "$Root\Cache\Maven",
        "$Root\Cache\Gradle",
        "$Root\Cache\NuGet",
        "$Root\Cache\npm",
        "$Root\Cache\pip",
        "$Root\Cache\JetBrains",
        "$Root\Cache\VSCode",
        "$Root\Cache\Docker",
        "$Root\Logs"
    )

    foreach ($Folder in $Folders)
    {
        Ensure-Directory $Folder
    }

    Write-Host "[OK] 目录结构已初始化"
}

function Configure-UserEnvironment()
{
    WriteTitle "配置基础环境变量"

    SetUserEnv "DEV_HOME" "D:\Dev"
    SetUserEnv "GRADLE_USER_HOME" "D:\Dev\Cache\Gradle"
    SetUserEnv "NUGET_PACKAGES" "D:\Dev\Cache\NuGet"
    SetUserEnv "PIP_CACHE_DIR" "D:\Dev\Cache\pip"
}

function Show-Summary()
{
    WriteTitle "初始化完成"
    Write-Host "开发目录: D:\Dev"
    Write-Host "npm 缓存: D:\Dev\Cache\npm"
    Write-Host "pip 缓存: D:\Dev\Cache\pip"
    Write-Host ""
    Write-Host "下一步可执行 Setp2.ps1 安装开发工具。"
}

Initialize-DevLayout
Configure-UserEnvironment
Show-Summary
