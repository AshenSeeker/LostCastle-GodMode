# LostCastle-GodMode

失落城堡（Lost Castle，Steam appid 434650）**本地玩家无敌** BepInEx 插件。

只护你自己，敌人照样挨打、照样死。不会让你打不动怪，也不会让关卡流程卡住。

> A BepInEx plugin that makes **only the local player** invincible in Lost Castle.
> Enemies still take damage and die normally.

---

## 先说清楚：这不是独立程序

**单下这个 DLL 扔进游戏，什么都不会发生。** 它寄生在 BepInEx 上，必须先装 BepInEx。

```
游戏根目录\
├── Lost_Castle.exe
├── winhttp.dll              ← BepInEx 的进程劫持入口
├── doorstop_config.ini      ← BepInEx 配置
├── .doorstop_version        ← BepInEx 配置
└── BepInEx\
    ├── core\                ← BepInEx 本体
    └── plugins\
        └── LostCastleGodMode.dll   ← 本插件，只需这一个文件
```

---

## 安装

### 第 1 步：装 BepInEx 5.4.x（x64）

1. 去 [BepInEx Releases](https://github.com/BepInEx/BepInEx/releases) 下最新的 **5.4.x** 的
   `BepInEx_win_x64_*.zip`。**认准 x64** —— 这个游戏是 64 位的，x86 版不会加载。
   （本插件在 `5.4.23.6` 上验证通过。）
2. 解压，把里面的东西**全部**丢进游戏根目录，和 `Lost_Castle.exe` 同级。
   解压完你应该能直接看到 `winhttp.dll`、`doorstop_config.ini`、`BepInEx\` 这三样。
3. **先启动一次游戏再关掉。** 这一步是为了让 BepInEx 生成 `BepInEx\plugins\` 和日志文件。
   第一次启动会比较慢，正常。

> 仓库里**不附带** BepInEx 本体 —— 第三方二进制不适合二次分发。请从官方 release 取。

### 第 2 步：放插件

两种方式选一种：

**A. 下预编译版（省事）**

去 [Releases](../../releases) 下 `LostCastleGodMode.zip`，解压出 `LostCastleGodMode.dll`，
丢进 `BepInEx\plugins\`。

**B. 自己编译（放心）**

```powershell
.\build.ps1
```

脚本会用系统自带的 .NET Framework 编译器 `csc.exe` 重新编译 `src\GodModePlugin.cs`，
输出到 `dist\LostCastleGodMode.dll`。然后把产物复制到 `BepInEx\plugins\`。

编译需要这台机器上有游戏本体（脚本要从游戏的 `Managed` 目录取引用程序集）。
没装游戏就用 A。

### 第 3 步：验证

启动游戏，看 `BepInEx\LogOutput.log`，应该有这几行：

```
Loading [Lost Castle God Mode 1.0.0]
patched Creature.DamageCalculate / params=4
patched Creature.DamageCalculateByDebuff / params=2
patched Creature.DamageCalculate / params=1
patched Hero.Update (hp top-up)
Lost Castle God Mode ready. damage hooks=3
```

看到 `damage hooks=3` 就成了。进关卡挨打不掉血即生效。

---

## 原理

游戏是 Unity 2021.3 + Mono（不是 IL2CPP），血量逻辑全在 `Assembly-CSharp.dll` 的 `Teran` 命名空间里。

插件运行时用 Harmony 改了三个方法的入口：

| 目标 | 作用 |
|---|---|
| `Teran.Creature.DamageCalculate(Int32)` | 唯一真正写血量的方法 |
| `Teran.Creature.DamageCalculate(Int32, Int32, Boolean, Vector3)` | 重载，内部转调上面那个 |
| `Teran.Creature.DamageCalculateByDebuff(Int32, AttackInfo)` | 减益/持续伤害 |

Prefix 里判断「挨打的这个是不是本地玩家」——是就返回 `false` 吞掉整个调用，其余单位放行。
判断走 `DDSystem.Instance.GetLocalPlayer()`，不自己猜 Photon owner。

另外给 `Teran.Hero.Update` 挂了个 postfix 兜底：本地英雄活着但血不满时把 `CurrentHp` / `WhiteHp` 顶回 `maxHp`。
游戏自己有白条衰减逻辑，这一手是为了防止绕过 `DamageCalculate` 的零散扣血。

**没改原版任何文件。** 没碰 `Assembly-CSharp.dll`，没碰存档，没碰 `Lost_Castle.exe`。
BepInEx 只在内存里改方法入口。

**没 hook 死亡函数。** `die` / `DieOnGround` / `RpcBeAttackDie` 一律不动 —— 拦死亡容易把关卡流程卡死（比如过场、复活判定），
所以这里只做「不掉血」，不做「死不了」。

---

## 卸载

删掉这四样，游戏就回原样：

```
winhttp.dll
doorstop_config.ini
.doorstop_version
BepInEx\
```

只想关掉本插件、留着 BepInEx 装别的 mod？那就只删 `BepInEx\plugins\LostCastleGodMode.dll`。

---

## 常见问题

**放进去了没反应？**
看 `BepInEx\LogOutput.log` 有没有 `Loading [Lost Castle God Mode`。没有就是路径放错了，或者 BepInEx 没装成（认准 x64）。

**日志里 `damage hooks` 不是 3？**
说明游戏版本对不上。这插件是按 Unity 2021.3.25 的 `Assembly-CSharp` 写的；
游戏大更新后方法签名可能变了，那就得重新适配。

**联机能不能用？**
代码只判断「是不是本地玩家」，所以在联机里也只有你无敌。
但**别在联机里用** —— 这是单机游戏的东西，拿去联机等于破坏别人体验。
我只对单机生效这一件事负责，联机出任何问题和我无关。

**杀软报毒？**
BepInEx 的 `winhttp.dll` 靠 DLL 劫持工作，报毒是这类工具的常态。
本仓库的 DLL 是从 `src\GodModePlugin.cs` 编出来的，90 行，自己看一眼就知道干了什么 ——
不放心就自己 `build.ps1` 重编一份。

**校验下载的东西有没有被动过**

`v1.0.0` 的 `LostCastleGodMode.zip`：

```
SHA256  AF9E9B06B05A364B6D24D481634CB5A91C6B24E87CBC569ECC8AAD3E2D747915
```

解压出来的 `LostCastleGodMode.dll`（4608 bytes）：

```
SHA256  4249947F28081FA51BA884F63DA6781225A568B8D0D2BB8FD04529891BBF538B
```

PowerShell 里对一下：

```powershell
Get-FileHash .\LostCastleGodMode.dll -Algorithm SHA256
```

> 注意：自己重新编译出来的 DLL 哈希**不会**和这个一样（编译器嵌了时间戳）。
> 想确认自己编的那份对不对，看日志里的 `damage hooks=3` 更实在。

---

## 免责

仅供单机娱乐。这是**单机 PVE** 游戏，官方没有反作弊（本插件开发时全目录扫过，
无 EasyAntiCheat / BattlEye / 任何校验），社区里 BepInEx 插件也一堆。但：

- 出任何问题（存档损坏、成就失效、Steam 完整性校验报错、账号风险）**自己承担**
- 别联网联机用
- 别拿去卖

---

## 协议

MIT，见 [LICENSE](LICENSE)。
