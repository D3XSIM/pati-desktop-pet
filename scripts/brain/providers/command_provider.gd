class_name CommandProvider
extends BaseProvider
## Terminal komutuyla çalışan modeller (ör. llama.cpp llama-cli).
##
## Kullanıcı ayarlara bir komut şablonu yazar; {prompt} yerine sohbet metni konur:
##   llama-cli -m C:/modeller/model.gguf -no-cnv --no-display-prompt -n 120 -p "{prompt}"
##
## Komut kabuk (shell) üzerinden DEĞİL, doğrudan çalıştırılır; böylece prompt'taki
## özel karakterler komut enjeksiyonuna yol açmaz. Süreç cevaptan sonra kapanır,
## bellekte model kalmaz (ama her istekte model yeniden yüklendiği için yavaştır).


func chat(brain: Node, system: String, messages: Array, opts: Dictionary) -> Dictionary:
	var template := str(opts.get("command", "")).strip_edges()
	if template.is_empty():
		return fail(Lang.t("Komut şablonu boş. Ayarlardan bir komut gir."))
	if not "{prompt}" in template:
		return fail(Lang.t("Komut şablonunda {prompt} yer tutucusu olmalı."))
	var prompt := Personality.flatten(system, messages)
	var args := split_args(template)
	for i in args.size():
		args[i] = args[i].replace("{prompt}", prompt)
	var exe: String = args[0]
	args.remove_at(0)

	var thread := Thread.new()
	thread.start(_run.bind(exe, PackedStringArray(args)))
	var deadline := Time.get_ticks_msec() + int(float(opts.get("timeout", 30)) * 1000.0 * 2.0)
	while thread.is_alive():
		if Time.get_ticks_msec() > deadline:
			brain.keep_thread(thread)   # süreç bitince temizlenecek
			return fail(Lang.t("Komut zaman aşımına uğradı."))
		await brain.get_tree().create_timer(0.1).timeout
	var out: Dictionary = thread.wait_to_finish()
	if int(out.code) != 0 and str(out.text).strip_edges().is_empty():
		return fail(Lang.t("Komut hata kodu döndürdü (%d). Komutu terminalde deneyip kontrol et.") % int(out.code))
	var text := strip_echo(str(out.text), prompt)
	if text.is_empty():
		return fail(Lang.t("Komut boş çıktı verdi."))
	return success(text)


static func _run(exe: String, args: PackedStringArray) -> Dictionary:
	var output: Array = []
	var code := OS.execute(exe, args, output, false)
	return {"code": code, "text": "".join(output)}


## Çıktı prompt'u da içeriyorsa (yankı) onu ayıklar.
static func strip_echo(text: String, prompt: String) -> String:
	var t := text.strip_edges()
	var idx := t.find(prompt.strip_edges())
	if idx != -1:
		t = t.substr(idx + prompt.strip_edges().length())
	return t.strip_edges()


## "a b \"c d\" e" → ["a", "b", "c d", "e"]
static func split_args(command: String) -> Array[String]:
	var args: Array[String] = []
	var current := ""
	var in_quotes := false
	var has_token := false
	for ch in command:
		if ch == "\"":
			in_quotes = not in_quotes
			has_token = true
		elif ch in [" ", "\t"] and not in_quotes:
			if has_token:
				args.append(current)
				current = ""
				has_token = false
		else:
			current += ch
			has_token = true
	if has_token:
		args.append(current)
	return args
