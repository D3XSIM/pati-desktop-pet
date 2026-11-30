class_name ActivityWatcher
extends Node
## Ekranda ne olduğunu hafifçe izler (yalnızca Windows): öndeki pencerenin başlığı ve uygulaması,
## bilgisayardan ne kadar süredir uzak olduğun, hoparlörden ses gelip gelmediği, pil durumu.
##
## Ekran görüntüsü ALINMAZ; yalnızca bu birkaç bilgi okunur ve yalnızca bellekte kalır.
## Yardımcı program her ~2 saniyede bir satır JSON yazar; Pati bunu ayrı bir thread'de okur.
## Pati kapanınca yardımcı da kendini kapatır (Pati'nin süreç numarasını izler).
##
## Hafif olsun diye yardımcı, Windows'ta hazır bulunan .NET derleyicisiyle (csc.exe) ilk açılışta
## küçük bir .exe'ye derlenir (~10 MB bellek). Derleyici yoksa aynı kod PowerShell'de çalışır
## (~80 MB). Ayarlardan ("Ekranımı anlasın") kapatılabilir; kapalıyken hiçbir şey çalışmaz.

signal sampled(sample: Dictionary)

const SCRIPT_PATH := "user://activity_watch.ps1"
const SOURCE_PATH := "user://pati_watch.cs"
const EXE_PATH := "user://pati_watch.exe"
const CSC_PATHS := [
	"C:/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe",
	"C:/Windows/Microsoft.NET/Framework/v4.0.30319/csc.exe",
]
## Kaynak değişince yeniden derlensin diye sürüm (exe yanında saklanır).
const HELPER_VERSION := "3"

## Ortak C# kodu: hem .exe'ye derlenir hem PowerShell'de Add-Type ile çalışır.
const CS_CORE := r'''
using System;
using System.Text;
using System.Diagnostics;
using System.Runtime.InteropServices;
public static class PatiWatch {
  [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
  [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO p);
  [StructLayout(LayoutKind.Sequential)] struct SYSTEM_POWER_STATUS {
    public byte ACLineStatus; public byte BatteryFlag; public byte BatteryLifePercent; public byte SystemStatusFlag;
    public int BatteryLifeTime; public int BatteryFullLifeTime; }
  [DllImport("kernel32.dll")] static extern bool GetSystemPowerStatus(out SYSTEM_POWER_STATUS s);

  public static string Title() {
    var sb = new StringBuilder(512);
    GetWindowText(GetForegroundWindow(), sb, 512);
    return sb.ToString();
  }
  public static string ProcName() {
    uint pid; GetWindowThreadProcessId(GetForegroundWindow(), out pid);
    try { return Process.GetProcessById((int)pid).ProcessName; } catch { return ""; }
  }
  public static uint IdleSeconds() {
    var l = new LASTINPUTINFO(); l.cbSize = (uint)Marshal.SizeOf(l);
    if (!GetLastInputInfo(ref l)) return 0;
    return ((uint)Environment.TickCount - l.dwTime) / 1000;
  }
  // Pil yüzdesi (pil yoksa -1) ve şarja takılı mı.
  public static int Battery() {
    SYSTEM_POWER_STATUS s;
    if (!GetSystemPowerStatus(out s) || s.BatteryLifePercent == 255 || (s.BatteryFlag & 128) != 0) return -1;
    return s.BatteryLifePercent;
  }
  public static bool Charging() {
    SYSTEM_POWER_STATUS s;
    return GetSystemPowerStatus(out s) && s.ACLineStatus == 1;
  }

  [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
  [Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDeviceEnumerator {
    [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IntPtr devices);
    [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
  }
  [Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IMMDevice {
    [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
  }
  [Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IAudioMeterInformation { [PreserveSig] int GetPeakValue(out float peak); }

  static IAudioMeterInformation meter;
  static int uses;
  // Hoparlörden o an çıkan sesin seviyesi (0..1). Ses yoksa 0, okunamazsa -1.
  public static float Peak() {
    try {
      if (meter == null || ++uses > 120) {   // kulaklık takılırsa diye arada bir yeniden bağlan
        uses = 0;
        var e = (IMMDeviceEnumerator)(new MMDeviceEnumerator());
        IMMDevice d; e.GetDefaultAudioEndpoint(0, 1, out d);
        var iid = typeof(IAudioMeterInformation).GUID; object o;
        d.Activate(ref iid, 23, IntPtr.Zero, out o);
        meter = (IAudioMeterInformation)o;
      }
      float p; meter.GetPeakValue(out p); return p;
    } catch { meter = null; return -1f; }
  }

  static readonly string[] MusicApps = { "spotify", "itunes", "AppleMusic", "foobar2000", "aimp", "winamp", "MusicBee", "tidal", "deezer" };
  public static bool MusicAppRunning() {
    foreach (var n in MusicApps) { if (Process.GetProcessesByName(n).Length > 0) return true; }
    return false;
  }

  static string Esc(string s) {
    var b = new StringBuilder();
    foreach (var c in s) {
      if (c == '"' || c == '\\') { b.Append('\\').Append(c); }
      else if (c < ' ') { b.Append(' '); }
      else { b.Append(c); }
    }
    return b.ToString();
  }
  public static string Sample(float peak, bool music) {
    return "{\"title\":\"" + Esc(Title()) + "\",\"proc\":\"" + Esc(ProcName()) + "\",\"idle\":" + IdleSeconds()
      + ",\"peak\":" + peak.ToString("0.000", System.Globalization.CultureInfo.InvariantCulture)
      + ",\"music_app\":" + (music ? "true" : "false") + ",\"battery\":" + Battery()
      + ",\"charging\":" + (Charging() ? "true" : "false") + "}";
  }
}
'''

## .exe'nin giriş noktası
const CS_MAIN := r'''
public static class PatiWatchMain {
  public static void Main(string[] args) {
    int parent = args.Length > 0 ? int.Parse(args[0]) : -1;
    // Pencere uygulaması (konsolsuz): Console.OutputEncoding burada hata verir, akış elle açılır.
    var output = new System.IO.StreamWriter(System.Console.OpenStandardOutput(), new System.Text.UTF8Encoding(false));
    output.AutoFlush = true;
    bool music = false;
    for (int tick = 0; ; tick++) {
      if (parent > 0) {
        try { if (System.Diagnostics.Process.GetProcessById(parent).HasExited) return; } catch { return; }
      }
      if (tick % 5 == 0) music = PatiWatch.MusicAppRunning();
      float peak = 0f;
      for (int i = 0; i < 4; i++) { float p = PatiWatch.Peak(); if (p > peak) peak = p; System.Threading.Thread.Sleep(250); }
      try { output.WriteLine(PatiWatch.Sample(peak, music)); } catch { return; }
      System.Threading.Thread.Sleep(1000);
    }
  }
}
'''

## PowerShell yedeği (derleyici yoksa)
const PS_LOOP := r'''
param([int]$ParentPid)
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -TypeDefinition @"
__CORE__
"@
$tick = 0
$music = $false
while ($true) {
  if (-not (Get-Process -Id $ParentPid -ErrorAction SilentlyContinue)) { exit }
  if ($tick % 5 -eq 0) { $music = [PatiWatch]::MusicAppRunning() }
  $peak = 0.0
  for ($i = 0; $i -lt 4; $i++) { $p = [PatiWatch]::Peak(); if ($p -gt $peak) { $peak = $p }; Start-Sleep -Milliseconds 250 }
  try { [Console]::Out.WriteLine([PatiWatch]::Sample($peak, $music)); [Console]::Out.Flush() } catch { exit }
  $tick++
  Start-Sleep -Milliseconds 1000
}
'''

var mode := ""                  # "exe" | "powershell" | ""
var _pid := -1
var _stdio: FileAccess
var _thread: Thread
var _mutex := Mutex.new()
var _queue: Array[Dictionary] = []
var _running := false


static func supported() -> bool:
	return OS.get_name() == "Windows" and DisplayServer.get_name() != "headless"


func start() -> bool:
	if _running or not supported():
		return _running
	var exe := _ensure_exe()
	var info := {}
	if not exe.is_empty():
		info = OS.execute_with_pipe(exe, PackedStringArray([str(OS.get_process_id())]), true)
		mode = "exe"
	if info.is_empty():
		var f := FileAccess.open(SCRIPT_PATH, FileAccess.WRITE)
		if f == null:
			return false
		f.store_string(PS_LOOP.replace("__CORE__", CS_CORE))
		f.close()
		info = OS.execute_with_pipe("powershell.exe", PackedStringArray([
			"-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
			"-File", ProjectSettings.globalize_path(SCRIPT_PATH), str(OS.get_process_id()),
		]), true)
		mode = "powershell"
	if info.is_empty():
		mode = ""
		return false
	_pid = int(info.get("pid", -1))
	_stdio = info.get("stdio")
	_running = true
	_thread = Thread.new()
	_thread.start(_read_loop)
	return true


## Yardımcıyı .exe olarak hazırlar (gerekirse derler). Olmazsa "" döner.
static func _ensure_exe() -> String:
	var exe := ProjectSettings.globalize_path(EXE_PATH)
	var stamp := EXE_PATH + ".version"
	if FileAccess.file_exists(EXE_PATH) and FileAccess.file_exists(stamp) \
			and FileAccess.get_file_as_string(stamp).strip_edges() == HELPER_VERSION:
		return exe
	var csc := ""
	for c: String in CSC_PATHS:
		if FileAccess.file_exists(c):
			csc = c
			break
	if csc.is_empty():
		return ""
	var src := FileAccess.open(SOURCE_PATH, FileAccess.WRITE)
	if src == null:
		return ""
	src.store_string(CS_CORE + CS_MAIN)
	src.close()
	var out: Array = []
	# csc, "/" ile başlayan parçaları seçenek sanıyor: yollar ters bölü çizgiyle verilmeli.
	var code := OS.execute(csc, PackedStringArray([
		"/nologo", "/optimize+", "/target:winexe", "/out:" + exe.replace("/", "\\"),
		ProjectSettings.globalize_path(SOURCE_PATH).replace("/", "\\"),
	]), out, true)
	if code != 0 or not FileAccess.file_exists(EXE_PATH):
		push_warning("Ekran izleyici derlenemedi (%d), PowerShell kullanılacak." % code)
		return ""
	var v := FileAccess.open(stamp, FileAccess.WRITE)
	if v:
		v.store_string(HELPER_VERSION)
	return exe


func stop() -> void:
	if not _running:
		return
	_running = false
	if _pid > 0:
		OS.kill(_pid)
	_pid = -1
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	_thread = null


func is_running() -> bool:
	return _running


func _exit_tree() -> void:
	stop()


func _read_loop() -> void:
	while _running and _stdio != null and _stdio.is_open():
		var line := _stdio.get_line()
		if line.is_empty():
			if _stdio.get_error() != OK:
				break
			continue
		var data: Variant = JSON.parse_string(line)
		if typeof(data) == TYPE_DICTIONARY:
			_mutex.lock()
			_queue.append(data)
			_mutex.unlock()


func _process(_delta: float) -> void:
	if not _running:
		return
	_mutex.lock()
	var items := _queue.duplicate()
	_queue.clear()
	_mutex.unlock()
	for it in items:
		sampled.emit(it)
