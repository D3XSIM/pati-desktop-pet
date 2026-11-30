class_name Autostart
extends RefCounted
## "Bilgisayar açılınca başlat" ayarı.
## Windows: HKCU\...\Run kayıt defteri anahtarı (yönetici izni gerekmez).
## Linux:   ~/.config/autostart/pati.desktop
## Dönüş: boş metin = başarılı, değilse hata mesajı.

const RUN_KEY := "HKCU\\Software\\Microsoft\\Windows\\CurrentVersion\\Run"
const APP_NAME := "PatiDesktopPet"


static func set_enabled(enabled: bool) -> String:
	if OS.has_feature("editor"):
		return Lang.t("Otomatik başlatma yalnızca dışa aktarılmış (exe) sürümde çalışır.")
	var exe := OS.get_executable_path()
	match OS.get_name():
		"Windows":
			var args: PackedStringArray
			if enabled:
				args = ["add", RUN_KEY, "/v", APP_NAME, "/t", "REG_SZ", "/d", "\"%s\"" % exe, "/f"]
			else:
				args = ["delete", RUN_KEY, "/v", APP_NAME, "/f"]
			var code := OS.execute("reg", args)
			return "" if code == 0 or not enabled else Lang.t("Kayıt defterine yazılamadı (kod %d).") % code
		"Linux", "FreeBSD":
			var dir := OS.get_environment("HOME").path_join(".config/autostart")
			var path := dir.path_join("pati.desktop")
			if enabled:
				DirAccess.make_dir_recursive_absolute(dir)
				var f := FileAccess.open(path, FileAccess.WRITE)
				if f == null:
					return Lang.t("Otomatik başlatma dosyası yazılamadı.")
				f.store_string("[Desktop Entry]\nType=Application\nName=Pati\nExec=\"%s\"\nX-GNOME-Autostart-enabled=true\n" % exe)
			elif FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
			return ""
		_:
			return Lang.t("Bu işletim sisteminde otomatik başlatma henüz desteklenmiyor.")
