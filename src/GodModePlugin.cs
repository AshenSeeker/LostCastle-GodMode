using System;
using System.Reflection;
using BepInEx;
using BepInEx.Logging;
using HarmonyLib;
using Teran;

namespace LostCastleGodMode
{
    [BepInPlugin("local.lostcastle.godmode", "Lost Castle God Mode", "1.0.0")]
    public class GodModePlugin : BaseUnityPlugin
    {
        internal static ManualLogSource Log;

        private void Awake()
        {
            Log = Logger;

            var harmony = new Harmony("local.lostcastle.godmode");
            var prefix = new HarmonyMethod(typeof(GodModePlugin).GetMethod(
                "DamagePrefix", BindingFlags.Static | BindingFlags.NonPublic));

            int patched = 0;
            foreach (var m in typeof(Creature).GetMethods(
                BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.DeclaredOnly))
            {
                if (m.Name != "DamageCalculate" && m.Name != "DamageCalculateByDebuff") continue;
                harmony.Patch(m, prefix, null);
                patched++;
                Log.LogInfo("patched Creature." + m.Name + " / params=" + m.GetParameters().Length);
            }

            // 只用护盾式的补血收尾，不碰 die / DieOnGround / RpcBeAttackDie
            var heroUpdate = typeof(Hero).GetMethod("Update",
                BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.DeclaredOnly);
            if (heroUpdate != null)
            {
                harmony.Patch(heroUpdate, null, new HarmonyMethod(typeof(GodModePlugin).GetMethod(
                    "HeroUpdatePostfix", BindingFlags.Static | BindingFlags.NonPublic)));
                Log.LogInfo("patched Hero.Update (hp top-up)");
            }

            Log.LogInfo("Lost Castle God Mode ready. damage hooks=" + patched);
        }

        /// <summary>本地玩家英雄：返回 false 吞掉这次伤害；其余单位照常。</summary>
        private static bool DamagePrefix(Creature __instance)
        {
            try
            {
                if (__instance == null) return true;
                var dd = DDSystem.Instance;
                if (dd == null) return true;
                var local = dd.GetLocalPlayer();
                if (local == null) return true;
                return !ReferenceEquals(local, __instance);
            }
            catch
            {
                return true;
            }
        }

        /// <summary>兜底：本地英雄活着但血不满时顶回满血。</summary>
        private static void HeroUpdatePostfix(Hero __instance)
        {
            try
            {
                if (__instance == null) return;
                var dd = DDSystem.Instance;
                if (dd == null) return;
                var local = dd.GetLocalPlayer();
                if (local == null || !ReferenceEquals(local, __instance)) return;
                if (!__instance.IsAlive) return;

                var pi = __instance.propertiesInspector;
                if (pi == null) return;
                int max = pi.maxHp;
                if (pi.CurrentHp < max)
                {
                    pi.CurrentHp = max;
                    pi.WhiteHp = max;
                }
            }
            catch
            {
            }
        }
    }
}
