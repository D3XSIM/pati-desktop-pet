extends Node
## Test çalıştırıcı.
##   godot --headless --path . res://tests/run_tests.tscn
## (Sahne olarak çalışır ki autoload'lar — Settings, Brain... — yüklü olsun.)
## Çıkış kodu: 0 = hepsi geçti, 1 = en az bir hata.


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	# Testler Türkçe metinlere bakar: sistem dili ya da ayar ne olursa olsun Türkçe çalış.
	Lang.set_language("tr")
	var total_tests := 0
	var total_checks := 0
	var all_failures: Array[String] = []
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	for file in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")) or file == "test_case.gd":
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null:
			all_failures.append("%s yüklenemedi" % file)
			continue
		var suite: TestCase = script.new()
		for method in script.get_script_method_list():
			var name: String = method.name
			if not name.begins_with("test_"):
				continue
			suite.current_test = "%s › %s" % [file.get_basename(), name]
			var before := suite.checks
			await suite.call(name)
			total_tests += 1
			if suite.checks == before:
				suite.failures.append("%s: hiç kontrol çalışmadı (betik hatası olabilir)" % suite.current_test)
		total_checks += suite.checks
		all_failures.append_array(suite.failures)
		print("  %s %s" % ["✗" if not suite.failures.is_empty() else "✓", file])

	print("")
	for f in all_failures:
		printerr("  HATA  " + f)
	print("%d test, %d kontrol, %d hata" % [total_tests, total_checks, all_failures.size()])
	get_tree().quit(1 if not all_failures.is_empty() else 0)
