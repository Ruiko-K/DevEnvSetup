# =====================================
# Dev Environment Configurator
# Stage 3
# Windows PowerShell 5.1 Compatible
# 配置开发环境缓存目录与国内下载源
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

function Write-Utf8NoBomFile($Path, $Content)
{
    $Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $Utf8NoBom)
}

function SetUserEnv($Name, $Value)
{
    [Environment]::SetEnvironmentVariable($Name, $Value, "User")
    Set-Item -Path ("Env:" + $Name) -Value $Value
    Write-Host "$Name=$Value"
}

function Initialize-DevLayout()
{
    WriteTitle "初始化缓存目录和环境变量"

    $Folders = @(
        "$Root",
        "$Root\Cache\Maven",
        "$Root\Cache\Gradle",
        "$Root\Cache\NuGet",
        "$Root\Cache\npm",
        "$Root\Cache\pip"
    )

    foreach ($Folder in $Folders)
    {
        Ensure-Directory $Folder
    }

    SetUserEnv "DEV_HOME" "D:\Dev"
    SetUserEnv "GRADLE_USER_HOME" "D:\Dev\Cache\Gradle"
    SetUserEnv "NUGET_PACKAGES" "D:\Dev\Cache\NuGet"
    SetUserEnv "PIP_CACHE_DIR" "D:\Dev\Cache\pip"
}

function Test-Tool($CommandName)
{
    return ($null -ne (Get-Command $CommandName -ErrorAction SilentlyContinue))
}

function Ensure-MavenConfig()
{
    WriteTitle "配置 Maven"

    $MavenConfigDir = Join-Path $HOME ".m2"
    Ensure-Directory $MavenConfigDir

    $MavenSettingFile = Join-Path $MavenConfigDir "settings.xml"

    $MavenContent = @"
<settings>

    <localRepository>D:/Dev/Cache/Maven</localRepository>

    <mirrors>
        <mirror>
            <id>aliyun-public</id>
            <name>Aliyun Maven Public</name>
            <url>https://maven.aliyun.com/repository/public</url>
            <mirrorOf>central,jcenter</mirrorOf>
        </mirror>
        <mirror>
            <id>aliyun-google</id>
            <name>Aliyun Maven Google</name>
            <url>https://maven.aliyun.com/repository/google</url>
            <mirrorOf>google</mirrorOf>
        </mirror>
        <mirror>
            <id>aliyun-gradle-plugin</id>
            <name>Aliyun Gradle Plugin</name>
            <url>https://maven.aliyun.com/repository/gradle-plugin</url>
            <mirrorOf>gradle-plugin</mirrorOf>
        </mirror>
    </mirrors>

</settings>
"@

    Write-Utf8NoBomFile $MavenSettingFile $MavenContent

    Write-Host "[OK] Maven 本地仓库 -> D:\Dev\Cache\Maven"
    Write-Host "[OK] Maven 镜像源 -> 阿里云"
}

function Ensure-GradleConfig()
{
    WriteTitle "配置 Gradle"

    $GradleHome = "D:\Dev\Cache\Gradle"
    $InitDir = Join-Path $GradleHome "init.d"
    Ensure-Directory $InitDir

    $GradleInitFile = Join-Path $InitDir "repositories.gradle"

    $GradleContent = @"
allprojects {
    repositories.all { repo ->
        if (repo instanceof org.gradle.api.artifacts.repositories.MavenArtifactRepository) {
            def repoUrl = repo.url.toString()

            if (repoUrl.startsWith('https://repo.maven.apache.org/maven2') ||
                repoUrl.startsWith('https://repo1.maven.org/maven2') ||
                repoUrl.startsWith('https://jcenter.bintray.com')) {
                repo.setUrl('https://maven.aliyun.com/repository/public')
            }

            if (repoUrl.startsWith('https://dl.google.com/dl/android/maven2') ||
                repoUrl.startsWith('https://maven.google.com')) {
                repo.setUrl('https://maven.aliyun.com/repository/google')
            }

            if (repoUrl.startsWith('https://plugins.gradle.org/m2')) {
                repo.setUrl('https://maven.aliyun.com/repository/gradle-plugin')
            }
        }
    }

    repositories {
        maven { url 'https://maven.aliyun.com/repository/public' }
        maven { url 'https://maven.aliyun.com/repository/google' }
        maven { url 'https://maven.aliyun.com/repository/gradle-plugin' }
    }
}
"@

    Write-Utf8NoBomFile $GradleInitFile $GradleContent

    Write-Host "[OK] Gradle 缓存 -> D:\Dev\Cache\Gradle"
    Write-Host "[OK] Gradle 仓库镜像 -> 阿里云"
}

function Ensure-NodeConfig()
{
    WriteTitle "配置 Node.js / npm"

    if (!(Test-Tool "npm"))
    {
        Write-Host "[SKIP] npm 当前不可用，跳过配置"
        return
    }

    npm config set prefix "D:\Dev\Cache\npm" --location=user | Out-Null
    npm config set cache "D:\Dev\Cache\npm" --location=user | Out-Null
    npm config set registry "https://registry.npmmirror.com" --location=user | Out-Null
    npm config set disturl "https://npmmirror.com/mirrors/node" --location=user | Out-Null

    Write-Host "[OK] npm 全局目录 -> D:\Dev\Cache\npm"
    Write-Host "[OK] npm 缓存 -> D:\Dev\Cache\npm"
    Write-Host "[OK] npm 镜像源 -> npmmirror"
}

function Ensure-PythonConfig()
{
    WriteTitle "配置 Python / pip"

    $PipDir = Join-Path $HOME "pip"
    Ensure-Directory $PipDir

    $PipConfig = Join-Path $PipDir "pip.ini"

    $PipContent = @"
[global]
cache-dir=D:\Dev\Cache\pip
index-url=https://mirrors.cloud.tencent.com/pypi/simple
trusted-host=mirrors.cloud.tencent.com
timeout=120
"@

    Write-Utf8NoBomFile $PipConfig $PipContent

    Write-Host "[OK] pip 缓存 -> D:\Dev\Cache\pip"
    Write-Host "[OK] pip 镜像源 -> 腾讯云"
}

function Ensure-NuGetConfig()
{
    WriteTitle "配置 NuGet"

    $NuGetDir = Join-Path $HOME "AppData\Roaming\NuGet"
    Ensure-Directory $NuGetDir

    $NuGetConfig = Join-Path $NuGetDir "NuGet.Config"

    $NuGetContent = @"
<?xml version="1.0" encoding="utf-8"?>
<configuration>
    <config>
        <add key="globalPackagesFolder" value="D:\Dev\Cache\NuGet" />
    </config>
    <packageSources>
        <clear />
        <add key="NuGet China CDN" value="https://nuget.cdn.azure.cn/v3/index.json" protocolVersion="3" />
        <add key="NuGet Official" value="https://api.nuget.org/v3/index.json" protocolVersion="3" />
    </packageSources>
</configuration>
"@

    Write-Utf8NoBomFile $NuGetConfig $NuGetContent

    Write-Host "[OK] NuGet 缓存 -> D:\Dev\Cache\NuGet"
    Write-Host "[OK] NuGet 源 -> 中国 CDN + 官方回退"
}

function Show-Summary()
{
    WriteTitle "配置完成摘要"
    Write-Host "Maven  缓存: D:\Dev\Cache\Maven"
    Write-Host "Gradle 缓存: D:\Dev\Cache\Gradle"
    Write-Host "NuGet  缓存: D:\Dev\Cache\NuGet"
    Write-Host "npm    全局: D:\Dev\Cache\npm"
    Write-Host "npm    缓存: D:\Dev\Cache\npm"
    Write-Host "pip    缓存: D:\Dev\Cache\pip"
    Write-Host ""
    Write-Host "已切换的国内源:"
    Write-Host "- Maven / Gradle -> 阿里云"
    Write-Host "- npm            -> npmmirror"
    Write-Host "- pip            -> 腾讯云"
    Write-Host "- NuGet          -> 中国 CDN"
}

Write-Host ""
Write-Host "开发环境缓存与镜像配置脚本"
Write-Host "本脚本不会安装工具，只负责配置缓存目录和国内下载源。"

Initialize-DevLayout
Ensure-MavenConfig
Ensure-GradleConfig
Ensure-NodeConfig
Ensure-PythonConfig
Ensure-NuGetConfig
Show-Summary

Write-Host ""
WriteLine
Write-Host "处理完成"
Write-Host "如需生效，请重新打开 PowerShell 或重新加载对应工具。"
WriteLine

pause
