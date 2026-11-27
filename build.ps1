<#
    build.ps1 — 用 .NET Framework 自带的 csc.exe 编译 LostCastleGodMode.dll

    为什么不用 dotnet build：
      这游戏的托管程序集是按 .NET 4.x / Unity Mono 编的，用系统 csc 直接引用
      游戏自带的 dll 最稳，不需要装 SDK、不需要 NuGet。

    为什么必须 /noconfig /nostdlib+：
      /noconfig     不加会读 csc.rsp，引入系统 System.dll，与游戏 Managed 里
                    同标识的程序集撞出 CS1703「重复标识」。
      /nostdlib+    完全不引用系统引用程序集，全部走游戏自带的那份。

    用法:
      .\build.ps1
      .\build.ps1 -GamePath "D:\Steam\steamapps\common\Lost Castle"
#>

[CmdletBinding()]
param(
    [string]$GamePath = "",
    [string]$OutDir   = ""
)

$ErrorActionPreference = 'Stop'

# $PSScriptRoot 在 param 默认值里可能取不到，这里补一次
if (-not $OutDir) { $OutDir = Join-Path $PSScriptRoot 'dist' }

function Fail($msg) {
    Write-Host "[FAIL] $msg" -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------- 找游戏目录
$candidates = @()
if ($GamePath) { $candidates += $GamePath }
$candidates += @(
    'E:\SteamLibrary\steamapps\common\Lost Castle',
    'C:\Program Files (x86)\Steam\steamapps\common\Lost Castle',
    'D:\SteamLibrary\steamapps\common\Lost Castle',
    'D:\Steam\steamapps\common\Lost Castle',
    'E:\Steam\steamapps\common\Lost Castle'
)
# 顺便问一下注册表里 Steam 装哪了
try {
    $steam = (Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction Stop).SteamPath
    if ($steam) {
        $candidates += (Join-Path $steam 'steamapps\common\Lost Castle')
    }
} catch { }

$resolved = $null
foreach ($c in $candidates) {
    if ($c -and (Test-Path (Join-Path $c 'Lost_Castle.exe'))) { $resolved = $c; break }
}

if (-not $resolved) {
    Fail @"
找不到游戏目录。请手动指定：

    .\build.ps1 -GamePath "你的\steamapps\common\Lost Castle"

（如果你只是想用现成的 DLL，不用编译 —— 去 Releases 下 zip 就行。）
"@
}

$GamePath = $resolved
$Managed  = Join-Path $GamePath 'Lost_Castle_Data\Managed'
$BepCore  = Join-Path $GamePath 'BepInEx\core'

Write-Host "游戏目录 : $GamePath"  -ForegroundColor Cyan
Write-Host "托管程序集: $Managed"  -ForegroundColor Cyan
Write-Host "BepInEx  : $BepCore"  -ForegroundColor Cyan

if (-not (Test-Path (Join-Path $Managed 'Assembly-CSharp.dll'))) {
    Fail "缺少 $Managed\Assembly-CSharp.dll —— 这个路径不像游戏根目录。"
}
if (-not (Test-Path (Join-Path $BepCore 'BepInEx.dll'))) {
    Fail @"
缺少 $BepCore\BepInEx.dll —— 还没装 BepInEx。

先装 BepInEx 5.4.x x64（见 README），再回来编译。
"@
}

# ---------------------------------------------------------------- 找编译器
$cscCandidates = @(
    "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe"
)
$csc = $cscCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $csc) {
    Fail @"
找不到 csc.exe。

它随 .NET Framework 4.x 一起装在 C:\Windows\Microsoft.NET\Framework64\v4.0.30319\
如果确实没有，装一下 .NET Framework 4.8 运行时即可（Windows 10/11 通常自带）。
"@
}
Write-Host "编译器   : $csc"  -ForegroundColor Cyan

# ---------------------------------------------------------------- 引用清单
$refs = @(
    'mscorlib.dll',
    'System.dll',
    'System.Core.dll',
    'netstandard.dll',              # 缺它报 CS0012: System.Object 在未引用的 netstandard 中定义
    'UnityEngine.dll',
    'UnityEngine.CoreModule.dll',
    'Assembly-CSharp.dll',          # Teran.* 全在这里
    'Photon3Unity3D.dll',
    'PhotonRealtime.dll',
    'PhotonUnityNetworking.dll'     # 缺这三个报 CS0012: MonoBehaviourPun / IPunObservable
)

$refArgs = @()
foreach ($r in $refs) {
    $p = Join-Path $Managed $r
    if (-not (Test-Path $p)) { Fail "缺少引用程序集: $p" }
    $refArgs += "/r:`"$p`""
}
foreach ($r in @('BepInEx.dll', '0Harmony.dll')) {
    $p = Join-Path $BepCore $r
    if (-not (Test-Path $p)) { Fail "缺少引用程序集: $p" }
    $refArgs += "/r:`"$p`""
}

# ---------------------------------------------------------------- 编译
$src = Join-Path $PSScriptRoot 'src\GodModePlugin.cs'
if (-not (Test-Path $src)) { Fail "找不到源码: $src" }

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
$out = Join-Path $OutDir 'LostCastleGodMode.dll'

Write-Host "`n编译中..." -ForegroundColor Yellow

$cscArgs = @(
    '/nologo',
    '/noconfig',                    # 不读 csc.rsp，避免 CS1703
    '/nostdlib+',                   # 不引用系统引用程序集
    '/target:library',
    '/optimize+',
    '/platform:x64',
    '/langversion:5',               # 老 csc 只支持到 C# 5
    "/out:`"$out`""
) + $refArgs + @("`"$src`"")

& $csc @cscArgs
if ($LASTEXITCODE -ne 0) { Fail "编译失败，退出码 $LASTEXITCODE" }

if (-not (Test-Path $out)) { Fail "编译声称成功但没有产物: $out" }

$hash = (Get-FileHash $out -Algorithm SHA256).Hash
$size = (Get-Item $out).Length

Write-Host "`n[OK] 编译成功" -ForegroundColor Green
Write-Host "  产物 : $out"
Write-Host "  大小 : $size bytes"
Write-Host "  SHA256: $hash"

# ---------------------------------------------------------------- 顺手装进去
$pluginDir = Join-Path $GamePath 'BepInEx\plugins'
if (Test-Path $pluginDir) {
    $dest = Join-Path $pluginDir 'LostCastleGodMode.dll'
    Copy-Item $out $dest -Force
    Write-Host "`n[OK] 已复制到 $dest" -ForegroundColor Green
    Write-Host "     启动游戏后看 BepInEx\LogOutput.log 找 'damage hooks=3'"
} else {
    Write-Host "`n[!] 没找到 $pluginDir，请手动把 DLL 复制进去" -ForegroundColor Yellow
}
