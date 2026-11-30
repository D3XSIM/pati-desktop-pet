class_name ActivityWatcher
extends Node
## Ekranda ne olduğunu hafifçe izler (yalnızca Windows): öndeki pencerenin başlığı ve uygulaması,
## bilgisayardan ne kadar süredir uzak olduğun, hoparlörden ses gelip gelmediği.
##
## Ekran görüntüsü ALINMAZ; yalnızca bu birkaç bilgi okunur ve yalnızca bellekte kalır.
## Tek bir gizli PowerShell süreci her ~2 saniyede bir satır JSON yazar; Pati bunu ayrı bir
## thread'de okur. Pati kapanınca süreç de kendini kapatır (Pati'nin süreç numarasını izler).
## Ayarlardan ("Ekranımı anlasın") kapatılabilir; kapalıyken süreç hiç başlamaz.

signal sampled(sample: Dictionary)

const SCRIPT_PATH := "user://activity_watch.ps1"

const PS_SCRIPT := r'''
param([int]$ParentPid)
$ErrorActionPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
Add-Type -TypeDefinition @"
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
}
"@
$musicApps = 'spotify','itunes','AppleMusic','foobar2000','aimp','winamp','MusicBee','tidal','deezer'
$tick = 0
$hasMusic = $false
while ($true) {
  if (-not (Get-Process -Id $ParentPid -ErrorAction SilentlyContinue)) { exit }
  if ($tick % 5 -eq 0) { $hasMusic = [bool](Get-Process -Name $musicApps -ErrorAction SilentlyContinue) }
  $peak = 0.0
  for ($i = 0; $i -lt 4; $i++) { $p = [PatiWatch]::Peak(); if ($p -gt $peak) { $peak = $p }; Start-Sleep -Milliseconds 250 }
  $o = [ordered]@{ title = [PatiWatch]::Title(); proc = [PatiWatch]::ProcName(); idle = [PatiWatch]::IdleSeconds(); peak = [math]::Round($peak, 3); music_app = $hasMusic }
  try { [Console]::Out.WriteLine(($o | ConvertTo-Json -Compress)); [Console]::Out.Flush() } catch { exit }
  $tick++
  Start-Sleep -Milliseconds 1000
}
'''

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
	var f := FileAccess.open(SCRIPT_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(PS_SCRIPT)
	f.close()
	var info := OS.execute_with_pipe("powershell.exe", PackedStringArray([
		"-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden",
		"-File", ProjectSettings.globalize_path(SCRIPT_PATH), str(OS.get_process_id()),
	]), true)
	if info.is_empty():
		return false
	_pid = int(info.get("pid", -1))
	_stdio = info.get("stdio")
	_running = true
	_thread = Thread.new()
	_thread.start(_read_loop)
	return true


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
