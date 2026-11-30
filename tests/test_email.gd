extends TestCase
## E-posta: başlık çözme ve sahte sunucuya karşı IMAP/SMTP (tools/mock_mail_server.py).


func _client() -> EmailClient:
	var c := EmailClient.new()
	c.address = "pati@ornek.test"
	c.password = "test-sifre"
	c.imap_host = "127.0.0.1"
	c.imap_port = 1143
	c.smtp_host = "127.0.0.1"
	c.smtp_port = 1025
	c.use_tls = false
	return c


func _server_up() -> bool:
	var tcp := StreamPeerTCP.new()
	tcp.connect_to_host("127.0.0.1", 1143)
	var deadline := Time.get_ticks_msec() + 1500
	while tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < deadline:
		tcp.poll()
		OS.delay_msec(10)
	var up := tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED
	tcp.disconnect_from_host()
	if not up:
		print("    (sahte e-posta sunucusu kapalı, e-posta ağ testleri atlandı)")
		assert_true(true)
	return up


func test_decode_headers() -> void:
	assert_eq(EmailClient.decode_words("=?UTF-8?B?QXnFn2UgWcSxbG1heg==?="), "Ayşe Yılmaz")
	assert_eq(EmailClient.decode_words("=?UTF-8?Q?Yar=C4=B1nki_toplant=C4=B1?="), "Yarınki toplantı")
	assert_eq(EmailClient.decode_words("=?ISO-8859-9?Q?Karne_g=FCn=FC_=FEenli=F0i?="), "Karne günü şenliği")
	assert_eq(EmailClient.decode_words("Merhaba"), "Merhaba")
	assert_eq(EmailClient.display_name("\"Ali Veli\" <ali@x.test>"), "Ali Veli")
	assert_eq(EmailClient.display_name("kargo@magaza.test"), "kargo@magaza.test")
	var h := EmailClient.parse_headers("Subject: Uzun\r\n konu\r\nFrom: a@b.test\r\n")
	assert_eq(h.subject, "Uzun konu")


func test_provider_and_address_checks() -> void:
	assert_eq(EmailClient.provider_for("ben@gmail.com").imap, "imap.gmail.com")
	assert_true(EmailClient.provider_for("ben@hotmail.com").is_empty(), "Outlook OAuth ister, desteklenmiyor")
	assert_true(EmailClient.valid_address("ayse@ornek.test"))
	assert_false(EmailClient.valid_address("ayse@"))
	assert_false(EmailClient.valid_address("a b@c.test"))
	var msg := EmailClient.build_message("pati@ornek.test", ["ayse@ornek.test"] as Array[String], "Şeker", "Merhaba\nDünya")
	assert_true("Subject: =?UTF-8?B?" in msg)
	assert_true("Content-Transfer-Encoding: base64" in msg)
	assert_false("\n.\r\n" in msg, "gövde nokta satırı içermemeli")


func test_check_unread_against_mock() -> void:
	if not _server_up():
		return
	var r := _client().check_unread(2)
	assert_true(r.ok, str(r))
	assert_eq(int(r.total), 3)
	assert_eq((r.mails as Array).size(), 2, "en fazla istenen kadar")
	assert_eq(r.mails[0].from, "kargo@magaza.test", "en yeni önce")
	assert_eq(r.mails[1].from, "Okul")
	assert_eq(r.mails[1].subject, "Karne günü şenliği")
	var bad := _client()
	bad.password = "yanlis"
	var b := bad.check_unread()
	assert_false(b.ok)
	assert_false("yanlis" in str(b.error), "şifre hata mesajına sızmamalı")


func test_send_against_mock() -> void:
	if not _server_up():
		return
	var r := _client().send("ayse@ornek.test", "Merhaba", "Pati'den selamlar!")
	assert_true(r.ok, str(r))
	assert_false(_client().send("gecersiz", "x", "y").ok, "geçersiz alıcı")


func _with_mock_ai(fn: Callable) -> void:
	var old := {"preset": Settings.ai("preset"), "base_url": Settings.ai("base_url"), "tools": Settings.ai("tools")}
	Settings.set_value("ai", "preset", "custom", false)
	Settings.set_value("ai", "base_url", "http://127.0.0.1:8765/v1", false)
	Settings.set_value("ai", "tools", true, false)
	var old_mem: PetMemory = Brain.memory
	Brain.memory = PetMemory.new(temp_path("email_memory.json"))
	EmailClient.test_client = _client()
	await fn.call()
	EmailClient.test_client = null
	Brain.memory = old_mem
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path("email_memory.json")))
	for k in old:
		Settings.set_value("ai", k, old[k], false)


func _llm_up() -> bool:
	var res: Dictionary = await Brain.request_json(HTTPClient.METHOD_GET, "http://127.0.0.1:8765/v1/models", PackedStringArray(), null, 3.0)
	return res.ok


func test_model_checks_and_drafts_email() -> void:
	if not _server_up() or not await _llm_up():
		assert_true(true)
		return
	await _with_mock_ai(func() -> void:
		var used: Array[String] = []
		var drafts: Array = []
		var got := {}
		var on_tool := func(name: String, _s: String) -> void: used.append(name)
		var on_draft := func(to: String, subject: String, body: String) -> void: drafts.append([to, subject, body])
		var on_reply := func(reply: String, _a: String, _m: int) -> void: got["reply"] = reply
		Brain.tool_used.connect(on_tool)
		Brain.email_draft.connect(on_draft)
		Brain.reply_ready.connect(on_reply)
		await Brain.ask("Yeni mail var mı?")
		assert_true("check_email" in used, str(used))
		assert_true("Okunmamış 3" in str(got.get("reply", "")), str(got))
		await Brain.ask("Ayşe'ye bir mail at")
		assert_eq(drafts.size(), 1, "taslak penceresi açılmalı")
		assert_eq(drafts[0][0], "ayse@ornek.test")
		Brain.tool_used.disconnect(on_tool)
		Brain.email_draft.disconnect(on_draft)
		Brain.reply_ready.disconnect(on_reply))
