class_name Taskbar
extends RefCounted
## Pati'yi görev çubuğundan ve Alt+Tab listesinden gizler (arka plan uygulaması gibi).
## Pati'ye tepsi ikonundan ya da kendisine sağ tıklayarak ulaşılır.
##
## Godot'nun bunun için bir ayarı yok. Windows'ta pencereye "araç penceresi"
## stili (WS_EX_TOOLWINDOW) eklenir. Bu işi, açılışta bir kez gizli çalışan küçük bir
## PowerShell komutu yapar (konsol penceresi açılmaz, Pati'yi bekletmez).
## Diğer işletim sistemlerinde şimdilik bir şey yapmaz.

const GWL_EXSTYLE := -20
const WS_EX_TOOLWINDOW := 0x80
const WS_EX_APPWINDOW := 0x40000


static func hide_window(window: Window) -> bool:
	if OS.get_name() != "Windows" or DisplayServer.get_name() == "headless":
		return false
	var hwnd := DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE, window.get_window_id())
	if hwnd == 0:
		return false
	var script := "\n".join([
		"$sig = '[DllImport(\"user32.dll\")] public static extern int GetWindowLong(IntPtr h, int i);",
		"[DllImport(\"user32.dll\")] public static extern int SetWindowLong(IntPtr h, int i, int v);",
		"[DllImport(\"user32.dll\")] public static extern bool ShowWindow(IntPtr h, int c);'",
		"$w = Add-Type -MemberDefinition $sig -Name PatiWin -Namespace Pati -PassThru",
		"$h = [IntPtr]%d" % hwnd,
		"$s = $w::GetWindowLong($h, %d)" % GWL_EXSTYLE,
		"$n = ($s -bor %d) -band (-bnot %d)" % [WS_EX_TOOLWINDOW, WS_EX_APPWINDOW],
		"if ($n -ne $s) {",
		"  [void]$w::ShowWindow($h, 0)",           # gizle (görev çubuğu düğmesi kalksın)
		"  [void]$w::SetWindowLong($h, %d, $n)" % GWL_EXSTYLE,
		"  [void]$w::ShowWindow($h, 4)",           # odak çalmadan yeniden göster
		"}",
	])
	# Tırnak ve satır sonu sorunları olmasın diye komut base64 (UTF-16LE) olarak gönderilir.
	var encoded := Marshalls.raw_to_base64(script.to_utf16_buffer())
	var pid := OS.create_process("powershell.exe", [
		"-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-EncodedCommand", encoded,
	], false)
	return pid > 0
