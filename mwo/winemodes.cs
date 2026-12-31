using System;
using System.Text;
using System.Runtime.InteropServices;
using Microsoft.Win32;
class T {
  [DllImport("user32.dll")] static extern int GetSystemMetrics(int n);
  static ushort W16(byte[] b, int o) { return BitConverter.ToUInt16(b, o); }
  static void Put16(byte[] b, int o, ushort v) { BitConverter.GetBytes(v).CopyTo(b, o); }
  static void Put32(byte[] b, int o, uint v) { BitConverter.GetBytes(v).CopyTo(b, o); }
  [STAThread] static void Main() {
    int w = GetSystemMetrics(0); int h = GetSystemMetrics(1);
    Console.WriteLine("screen {0}x{1}", w, h);
    byte[] dm = new byte[220];
    string name = @"\\.\DISPLAY1";
    byte[] nw = Encoding.Unicode.GetBytes(name);
    Array.Copy(nw, 0, dm, 0, Math.Min(nw.Length, 64));
    Put16(dm, 68, 220);
    Put32(dm, 72, 0x007C00A0);
    Put32(dm, 76, 0); Put32(dm, 80, 0);
    Put16(dm, 166, 96);
    Put32(dm, 168, 32);
    Put32(dm, 172, 1920);
    Put32(dm, 176, 1080);
    Put32(dm, 180, 0);
    Put32(dm, 184, 60);
    byte[] current = new byte[148];
    Array.Copy(dm, 72, current, 0, 148);
    using (var hklm = RegistryKey.OpenBaseKey(RegistryHive.LocalMachine, RegistryView.Default)) {
      string vpath = @"SYSTEM\CurrentControlSet\Hardware Profiles\Current\System\CurrentControlSet\Control\Video";
      using (var vk = hklm.OpenSubKey(vpath, true)) {
        if (vk == null) { Console.WriteLine("no video key"); return; }
        foreach (var g in vk.GetSubKeyNames()) {
          using (var sk = vk.OpenSubKey(g + @"\Sources", true)) {
            if (sk == null) continue;
            foreach (var s in sk.GetSubKeyNames()) {
              using (var k = sk.OpenSubKey(s, true)) {
                if (k == null) continue;
                k.SetValue("ModeCount", 1, RegistryValueKind.DWord);
                k.SetValue("Modes", dm, RegistryValueKind.Binary);
                k.SetValue("Current", current, RegistryValueKind.Binary);
                k.SetValue("Registry", current, RegistryValueKind.Binary);
                k.SetValue("Physical", current, RegistryValueKind.Binary);
                Console.WriteLine("patched {0}\\Sources\\{1}", g, s);
              }
            }
          }
        }
      }
    }
  }
}
