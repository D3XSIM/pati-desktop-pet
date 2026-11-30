class_name EmailClient
extends RefCounted
## Basit e-posta istemcisi: IMAP ile okunmamış postaları listeler, SMTP ile gönderir.
## Ek kütüphane gerekmez (Godot'nun TCP + TLS akışları kullanılır).
##
## Güvenlik:
## - Şifre (uygulama şifresi) Secrets ile şifreli saklanır; hiçbir yere yazılmaz, hatalarda gizlenir.
## - Gelen kutusu salt-okunur açılır (EXAMINE) ve başlıklar BODY.PEEK ile okunur: postalar
##   "okundu" olarak işaretlenmez, hiçbir şey silinmez.
## - Gönderme yalnızca kullanıcı taslak penceresinde "Gönder"e basınca yapılır; yapay zekâ
##   kendi başına e-posta gönderemez.
##
## Bu sınıftaki işlemler BEKLETİCİDİR (ağ bitene kadar döner); Brain bunları ayrı bir thread'de çalıştırır.

const TIMEOUT_MS := 20000

## Bilinen servisler: e-posta adresinin alan adına göre sunucular otomatik doldurulur.
## Not: Outlook/Hotmail artık uygulama şifresiyle IMAP'e izin vermiyor (OAuth gerekiyor).
const PROVIDERS := {
	"gmail.com": {"imap": "imap.gmail.com", "imap_port": 993, "smtp": "smtp.gmail.com", "smtp_port": 465},
	"googlemail.com": {"imap": "imap.gmail.com", "imap_port": 993, "smtp": "smtp.gmail.com", "smtp_port": 465},
	"yandex.com": {"imap": "imap.yandex.com", "imap_port": 993, "smtp": "smtp.yandex.com", "smtp_port": 465},
	"yandex.com.tr": {"imap": "imap.yandex.com", "imap_port": 993, "smtp": "smtp.yandex.com", "smtp_port": 465},
	"yahoo.com": {"imap": "imap.mail.yahoo.com", "imap_port": 993, "smtp": "smtp.mail.yahoo.com", "smtp_port": 465},
	"icloud.com": {"imap": "imap.mail.me.com", "imap_port": 993, "smtp": "smtp.mail.me.com", "smtp_port": 587},
	"me.com": {"imap": "imap.mail.me.com", "imap_port": 993, "smtp": "smtp.mail.me.com", "smtp_port": 587},
}

var address := ""
var password := ""
var imap_host := ""
var imap_port := 993
var smtp_host := ""
var smtp_port := 465
var use_tls := true          # testlerde sahte sunucu için false

var _tcp: StreamPeerTCP
var _tls: StreamPeerTLS
var _stream: StreamPeer
var _buf := PackedByteArray()


static func provider_for(addr: String) -> Dictionary:
	var domain := addr.get_slice("@", 1).to_lower().strip_edges()
	return PROVIDERS.get(domain, {})


## Testler gerçek ayarlar ve şifre yerine bunu kullanır.
static var test_client: EmailClient = null


static func from_settings() -> EmailClient:
	if test_client != null:
		return test_client
	var c := EmailClient.new()
	c.address = str(Settings.get_value("email", "address")).strip_edges()
	c.password = Secrets.get_api_key("email")
	var known := provider_for(c.address)
	c.imap_host = str(Settings.get_value("email", "imap_host")).strip_edges()
	c.smtp_host = str(Settings.get_value("email", "smtp_host")).strip_edges()
	c.imap_port = int(Settings.get_value("email", "imap_port"))
	c.smtp_port = int(Settings.get_value("email", "smtp_port"))
	if c.imap_host.is_empty() and not known.is_empty():
		c.imap_host = known.imap
		c.imap_port = known.imap_port
	if c.smtp_host.is_empty() and not known.is_empty():
		c.smtp_host = known.smtp
		c.smtp_port = known.smtp_port
	return c


func is_configured() -> bool:
	return not address.is_empty() and not password.is_empty() and not imap_host.is_empty()


func can_send() -> bool:
	return not address.is_empty() and not password.is_empty() and not smtp_host.is_empty()


# ------------------------------------------------------------------- IMAP

## Okunmamış postaların başlıkları (en yeni önce). Dönüş: {ok, error, total, mails: [{uid, from, subject, date}]}
func check_unread(limit := 5) -> Dictionary:
	if not is_configured():
		return {"ok": false, "error": Lang.t("E-posta ayarlanmamış (Ayarlar → E-posta).")}
	var err := _open(imap_host, imap_port, use_tls)
	if not err.is_empty():
		return {"ok": false, "error": err}
	var out := {"ok": false, "error": "", "total": 0, "mails": []}
	var greet := _read_line()
	if not greet.begins_with("* OK"):
		_close()
		return {"ok": false, "error": Lang.t("IMAP sunucusu cevap vermedi.")}
	var login := _imap("a1", "LOGIN %s %s" % [_quote(address), _quote(password)])
	if not login.ok:
		_close()
		return {"ok": false, "error": Lang.t("Giriş yapılamadı. Adresi ve uygulama şifresini kontrol et.")}
	if not _imap("a2", "EXAMINE INBOX").ok:
		_close()
		return {"ok": false, "error": Lang.t("Gelen kutusu açılamadı.")}
	var search := _imap("a3", "UID SEARCH UNSEEN")
	var uids: Array[int] = []
	for line: String in search.lines:
		if line.begins_with("* SEARCH"):
			for part in line.substr(8).split(" ", false):
				uids.append(int(part))
	uids.sort()
	out.total = uids.size()
	var pick := uids.slice(maxi(0, uids.size() - limit))
	pick.reverse()
	if not pick.is_empty():
		var ids := ",".join(pick.map(func(u: int) -> String: return str(u)))
		var fetch := _imap("a4", "UID FETCH %s (UID BODY.PEEK[HEADER.FIELDS (FROM SUBJECT DATE)])" % ids)
		var mails := parse_fetch(fetch.lines, fetch.literals)
		mails.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.uid) > int(b.uid))
		out.mails = mails
	_imap("a5", "LOGOUT")
	_close()
	out.ok = true
	return out


## Bir IMAP komutu gönderir, etiketli cevaba kadar okur. Dönüş: {ok, lines, literals}
func _imap(tag: String, command: String) -> Dictionary:
	_send_line("%s %s" % [tag, command])
	var lines: Array[String] = []
	var literals: Array[PackedByteArray] = []
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		var line := _read_line()
		if line == "\u0000":
			break
		lines.append(line)
		var m := RegEx.create_from_string("\\{(\\d+)\\}$").search(line)
		if m:
			literals.append(_read_bytes(int(m.get_string(1))))
			continue
		if line.begins_with(tag + " "):
			return {"ok": line.substr(tag.length() + 1).begins_with("OK"), "lines": lines, "literals": literals}
	return {"ok": false, "lines": lines, "literals": literals}


## FETCH cevabındaki başlık bloklarını ayrıştırır.
static func parse_fetch(lines: Array[String], literals: Array[PackedByteArray]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var li := 0
	for line in lines:
		if not line.begins_with("* ") or not "FETCH" in line:
			continue
		var uid_m := RegEx.create_from_string("UID (\\d+)").search(line)
		if li >= literals.size():
			break
		var headers := parse_headers(literals[li].get_string_from_utf8() if _is_utf8(literals[li]) else _latin(literals[li], false))
		li += 1
		out.append({"uid": int(uid_m.get_string(1)) if uid_m else 0,
			"from": display_name(str(headers.get("from", ""))),
			"subject": str(headers.get("subject", Lang.t("(konu yok)"))),
			"date": str(headers.get("date", ""))})
	return out


## "From: ..." gibi başlıkları ayrıştırır, devam satırlarını birleştirir, =?UTF-8?..?= kodlarını çözer.
static func parse_headers(raw: String) -> Dictionary:
	var out := {}
	var key := ""
	for line in raw.replace("\r\n", "\n").split("\n"):
		if line.is_empty():
			continue
		if line[0] in [" ", "\t"] and not key.is_empty():
			out[key] += " " + line.strip_edges()
		elif ":" in line:
			key = line.get_slice(":", 0).strip_edges().to_lower()
			out[key] = line.substr(line.find(":") + 1).strip_edges()
	for k in out:
		out[k] = decode_words(str(out[k]))
	return out


## RFC 2047: =?UTF-8?B?...?= ve =?ISO-8859-9?Q?...?= gibi kodlanmış sözcükleri çözer.
static func decode_words(text: String) -> String:
	var re := RegEx.create_from_string("=\\?([^?]+)\\?([bBqQ])\\?([^?]*)\\?=")
	var result := ""
	var pos := 0
	var last_was_word := false
	for m in re.search_all(text):
		var between := text.substr(pos, m.get_start() - pos)
		if not (last_was_word and between.strip_edges().is_empty()):
			result += between       # iki kodlu sözcük arasındaki boşluk atılır
		var charset := m.get_string(1).to_lower()
		var data := m.get_string(3)
		var bytes: PackedByteArray
		if m.get_string(2).to_lower() == "b":
			bytes = Marshalls.base64_to_raw(data)
		else:
			bytes = _q_decode(data)
		result += _decode_bytes(bytes, charset)
		pos = m.get_end()
		last_was_word = true
	result += text.substr(pos)
	return result


static func _q_decode(data: String) -> PackedByteArray:
	var out := PackedByteArray()
	var i := 0
	while i < data.length():
		var ch := data[i]
		if ch == "_":
			out.append(32)
		elif ch == "=" and i + 2 < data.length() and data.substr(i + 1, 2).is_valid_hex_number():
			out.append(data.substr(i + 1, 2).hex_to_int())
			i += 2
		else:
			out.append_array(ch.to_utf8_buffer())
		i += 1
	return out


static func _decode_bytes(bytes: PackedByteArray, charset: String) -> String:
	if charset in ["utf-8", "utf8", "us-ascii"]:
		return bytes.get_string_from_utf8()
	return _latin(bytes, charset in ["iso-8859-9", "windows-1254", "cp1254", "latin5"])


## Latin-1 / Latin-5 (Türkçe) baytları metne çevirir.
static func _latin(bytes: PackedByteArray, turkish: bool) -> String:
	var tr := {0xD0: "Ğ", 0xDD: "İ", 0xDE: "Ş", 0xF0: "ğ", 0xFD: "ı", 0xFE: "ş"}
	var s := ""
	for b in bytes:
		s += tr[b] if turkish and tr.has(b) else String.chr(b)
	return s


static func _is_utf8(bytes: PackedByteArray) -> bool:
	var s := bytes.get_string_from_utf8()
	return not s.is_empty() or bytes.is_empty()


## "Ali Veli <ali@ornek.com>" → "Ali Veli"; isim yoksa adres.
static func display_name(from: String) -> String:
	var f := from.strip_edges()
	var lt := f.find("<")
	if lt > 0:
		var name := f.substr(0, lt).strip_edges().trim_prefix("\"").trim_suffix("\"").strip_edges()
		if not name.is_empty():
			return name
	return f.trim_prefix("<").trim_suffix(">")


static func _quote(s: String) -> String:
	return "\"%s\"" % s.replace("\\", "\\\\").replace("\"", "\\\"")


# ------------------------------------------------------------------- SMTP

## E-posta gönderir. Dönüş: {ok, error}
func send(to: String, subject: String, body: String) -> Dictionary:
	if not can_send():
		return {"ok": false, "error": Lang.t("E-posta gönderme ayarlanmamış (Ayarlar → E-posta).")}
	var recipients: Array[String] = []
	for r in to.replace(";", ",").split(",", false):
		var addr := r.strip_edges()
		if not valid_address(addr):
			return {"ok": false, "error": Lang.t("Geçersiz alıcı adresi: %s") % addr}
		recipients.append(addr)
	if recipients.is_empty():
		return {"ok": false, "error": Lang.t("Alıcı adresi yok.")}
	var implicit_tls := use_tls and smtp_port == 465
	var err := _open(smtp_host, smtp_port, implicit_tls)
	if not err.is_empty():
		return {"ok": false, "error": err}
	var steps := [[ "", 220 ], ["EHLO pati.local", 250]]
	for st in steps:
		if not st[0].is_empty():
			_send_line(st[0])
		if _smtp_code() != st[1]:
			_close()
			return {"ok": false, "error": Lang.t("SMTP sunucusu beklenen cevabı vermedi.")}
	if use_tls and not implicit_tls:
		_send_line("STARTTLS")
		if _smtp_code() != 220:
			_close()
			return {"ok": false, "error": Lang.t("Sunucu şifreli bağlantıyı (STARTTLS) kabul etmedi.")}
		var tls_err := _start_tls(smtp_host)
		if not tls_err.is_empty():
			_close()
			return {"ok": false, "error": tls_err}
		_send_line("EHLO pati.local")
		_smtp_code()
	_send_line("AUTH LOGIN")
	var ok := _smtp_code() == 334
	if ok:
		_send_line(Marshalls.utf8_to_base64(address))
		ok = _smtp_code() == 334
	if ok:
		_send_line(Marshalls.utf8_to_base64(password))
		ok = _smtp_code() == 235
	if not ok:
		_close()
		return {"ok": false, "error": Lang.t("Giriş yapılamadı. Adresi ve uygulama şifresini kontrol et.")}
	_send_line("MAIL FROM:<%s>" % address)
	if _smtp_code() != 250:
		_close()
		return {"ok": false, "error": Lang.t("Gönderen adresi reddedildi.")}
	for r in recipients:
		_send_line("RCPT TO:<%s>" % r)
		if not _smtp_code() in [250, 251]:
			_close()
			return {"ok": false, "error": Lang.t("Alıcı reddedildi: %s") % r}
	_send_line("DATA")
	if _smtp_code() != 354:
		_close()
		return {"ok": false, "error": Lang.t("Sunucu postayı kabul etmedi.")}
	_stream.put_data(build_message(address, recipients, subject, body).to_utf8_buffer())
	_send_line(".")
	var sent := _smtp_code() == 250
	_send_line("QUIT")
	_close()
	return {"ok": sent, "error": "" if sent else Lang.t("Posta gönderilemedi.")}


static func valid_address(a: String) -> bool:
	return RegEx.create_from_string("^[^@\\s<>,;\"]+@[^@\\s<>,;\"]+\\.[A-Za-z]{2,}$").search(a) != null


## Postanın kendisi: UTF-8, gövde base64 (Türkçe karakterler bozulmasın).
static func build_message(from: String, to: Array[String], subject: String, body: String) -> String:
	var b64 := Marshalls.utf8_to_base64(body.replace("\r\n", "\n").replace("\n", "\r\n"))
	var wrapped: Array[String] = []
	for i in range(0, b64.length(), 76):
		wrapped.append(b64.substr(i, 76))
	var lines: Array[String] = [
		"From: <%s>" % from,
		"To: %s" % ", ".join(to.map(func(a: String) -> String: return "<%s>" % a)),
		"Subject: =?UTF-8?B?%s?=" % Marshalls.utf8_to_base64(subject),
		"Date: %s" % rfc2822_date(),
		"MIME-Version: 1.0",
		"Content-Type: text/plain; charset=UTF-8",
		"Content-Transfer-Encoding: base64",
		"X-Mailer: Pati Desktop Pet",
		"",
	]
	lines.append_array(wrapped)
	return "\r\n".join(lines) + "\r\n"


static func rfc2822_date() -> String:
	var days := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var d := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_system()))
	return "%s, %02d %s %d %02d:%02d:%02d +0000" % [days[int(d.weekday)], d.day, months[int(d.month) - 1], d.year, d.hour, d.minute, d.second]


## Çok satırlı SMTP cevabının kodunu okur ("250-..." satırları "250 " gelene kadar).
func _smtp_code() -> int:
	while true:
		var line := _read_line()
		if line == "\u0000" or line.length() < 3:
			return -1
		if line.length() == 3 or line[3] == " ":
			return int(line.substr(0, 3))
	return -1


# ------------------------------------------------------------------- Bağlantı

func _open(host: String, port: int, tls: bool) -> String:
	_buf = PackedByteArray()
	_tcp = StreamPeerTCP.new()
	if _tcp.connect_to_host(host, port) != OK:
		return Lang.t("Sunucuya bağlanılamadı (%s).") % host
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < deadline:
		_tcp.poll()
		OS.delay_msec(10)
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return Lang.t("Sunucuya bağlanılamadı (%s:%d).") % [host, port]
	_stream = _tcp
	if tls:
		return _start_tls(host)
	return ""


func _start_tls(host: String) -> String:
	_tls = StreamPeerTLS.new()
	if _tls.connect_to_stream(_tcp, host, TLSOptions.client()) != OK:
		return Lang.t("Güvenli bağlantı kurulamadı.")
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while _tls.get_status() == StreamPeerTLS.STATUS_HANDSHAKING and Time.get_ticks_msec() < deadline:
		_tls.poll()
		OS.delay_msec(10)
	if _tls.get_status() != StreamPeerTLS.STATUS_CONNECTED:
		return "Güvenli bağlantı (TLS) kurulamadı."
	_stream = _tls
	_buf = PackedByteArray()
	return ""


func _close() -> void:
	if _tls:
		_tls.disconnect_from_stream()
	if _tcp:
		_tcp.disconnect_from_host()
	_tls = null
	_tcp = null
	_stream = null


func _send_line(text: String) -> void:
	if _stream:
		_stream.put_data((text + "\r\n").to_utf8_buffer())


func _fill() -> bool:
	if _tls and _stream == _tls:
		_tls.poll()
	elif _tcp:
		_tcp.poll()
	var n := _stream.get_available_bytes() if _stream else 0
	if n > 0:
		var got: Array = _stream.get_partial_data(n)
		if got[0] == OK:
			_buf.append_array(got[1])
			return true
	return false


## Bir satır okur ("\r\n" olmadan). Zaman aşımında "\u0000" döner.
func _read_line() -> String:
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while Time.get_ticks_msec() < deadline:
		var nl := _buf.find(10)
		if nl != -1:
			var line := _buf.slice(0, nl)
			_buf = _buf.slice(nl + 1)
			var s := line.get_string_from_utf8()
			if s.is_empty() and not line.is_empty():
				s = _latin(line, false)
			return s.trim_suffix("\r")
		if not _fill():
			OS.delay_msec(5)
	return "\u0000"


func _read_bytes(count: int) -> PackedByteArray:
	var deadline := Time.get_ticks_msec() + TIMEOUT_MS
	while _buf.size() < count and Time.get_ticks_msec() < deadline:
		if not _fill():
			OS.delay_msec(5)
	var out := _buf.slice(0, count)
	_buf = _buf.slice(count)
	return out
