#!/usr/bin/env python3
"""Sahte LLM sunucusu: model kurmadan Pati'nin yapay zekâ bağlantısını test etmek için.

OpenAI uyumlu uç noktaları (LM Studio / llama-server gibi) ve Anthropic
Messages API biçimini taklit eder. Hiçbir dış kütüphane gerekmez.

Kullanım:
    python tools/mock_llm_server.py            # http://127.0.0.1:8765
    python tools/mock_llm_server.py 9000

Pati ayarlarında "Özel OpenAI uyumlu sunucu" seç, adres olarak
http://127.0.0.1:8765/v1 yaz. Testler de bu sunucuyu kullanır.

Anthropic taklidi için anahtar olarak "test-key" kullan; başka anahtar 401 döner.
"""
from __future__ import annotations

import hashlib
import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VALID_KEY = "test-key"


# --- Hava durumu / takvim / güncelleme taklitleri (Weather, CalendarIcs, UpdateCheck testleri) ---
GEO_PLACES = {
    "istanbul": {"name": "İstanbul", "country": "Türkiye", "latitude": 41.01384, "longitude": 28.94966},
    "ankara": {"name": "Ankara", "country": "Türkiye", "latitude": 39.91987, "longitude": 32.85427},
}

FORECAST = {
    "latitude": 41.0, "longitude": 28.95, "timezone": "Europe/Istanbul",
    "current": {"time": "2026-12-01T09:00", "temperature_2m": 12.4, "weather_code": 61, "wind_speed_10m": 14.2},
    "daily": {"time": ["2026-12-01", "2026-12-02"], "temperature_2m_max": [15.2, 13.1],
              "temperature_2m_min": [8.6, 7.9], "precipitation_probability_max": [70, 40], "weather_code": [61, 80]},
}

# Kurulum dosyası taklidi: /gh/download/ altından iner, özeti "digest" alanında verilir (GitHub gibi).
SETUP_NAME = "Pati-v9.9.9-windows-setup.exe"
SETUP_BYTES = b"MZ" + b"pati-sahte-kurulum " * 200
RELEASES = {
    "D3XSIM/pati-desktop-pet": {"tag_name": "v1.1.0", "name": "Pati 1.1.0",
                                "html_url": "https://github.com/D3XSIM/pati-desktop-pet/releases/tag/v1.1.0"},
    "D3XSIM/kurulumlu": {"tag_name": "v9.9.9", "name": "Pati 9.9.9", "html_url": "https://example.invalid/r",
                         "assets": [
                             {"name": "Pati-v9.9.9-linux.zip", "size": 10, "digest": "sha256:" + "0" * 64,
                              "browser_download_url": "http://127.0.0.1:8765/gh/download/Pati-v9.9.9-linux.zip"},
                             {"name": SETUP_NAME, "size": len(SETUP_BYTES),
                              "digest": "sha256:" + hashlib.sha256(SETUP_BYTES).hexdigest(),
                              "browser_download_url": "http://127.0.0.1:8765/gh/download/" + SETUP_NAME},
                         ]},
}

TEST_ICS = "\r\n".join([
    "BEGIN:VCALENDAR",
    "PRODID:-//Google Inc//Google Calendar 70.9054//EN",
    "VERSION:2.0",
    "X-WR-CALNAME:Pati Test",
    "BEGIN:VEVENT",
    "DTSTART:20261202T063000Z",
    "DTEND:20261202T071500Z",
    "UID:dis@ornek.test",
    "SUMMARY:Diş hekimi",
    "LOCATION:Kadıköy\\, İstanbul",
    "END:VEVENT",
    "BEGIN:VEVENT",
    "DTSTART;TZID=Europe/Istanbul:20261201T140000",
    "DTEND;TZID=Europe/Istanbul:20261201T150000",
    "RRULE:FREQ=WEEKLY;BYDAY=TU;COUNT=3",
    "UID:haftalik@ornek.test",
    "SUMMARY:Ekip toplantısı",
    "END:VEVENT",
    "END:VCALENDAR",
    "",
])


def last_user_text(messages: list) -> str:
    for m in reversed(messages):
        if m.get("role") == "user":
            content = m.get("content", "")
            return content if isinstance(content, str) else json.dumps(content)
    return ""


def wanted_tool(user_text: str):
    """Araç tanımları gönderildiyse, mesaja göre çağrılacak sahte araç."""
    t = user_text.lower()
    # Ajan: iki adımlı görev ("... nota yaz ve ... hatırlat"): önce not, sonra hatırlatıcı (tool_step 1)
    if "nota yaz" in t or "not al" in t:
        return "write_note", {"title": "Sahte not", "content": "süt, ekmek, yumurta"}
    if "spotify" in t:
        return "open_app", {"name": "Spotify"}
    if "düzenle" in t:
        return "organize_folder", {"folder": "Masaüstü"}
    if t.startswith("her ") or " her " in t:
        return "create_task", {"action": "check_email", "repeat": "daily", "time": "09:30"}
    if "saat" in t:
        return "get_time", {}
    if "hatırlat" in t:
        return "set_reminder", {"message": "Su iç", "minutes": 10}
    if "*" in t:
        return "calculate", {"expression": "12*7"}
    if "mail" in t and ("at" in t.split() or "gönder" in t):
        return "draft_email", {"to": "ayse@ornek.test", "subject": "Selam", "body": "Merhaba Ayşe!"}
    if "mail" in t:
        return "check_email", {}
    if "nedir" in t:
        return "web_search", {"query": "kara delik"}
    return None


def pet_reply(user_text: str) -> str:
    return json.dumps({"reply": f"Miyav! '{user_text[:40]}' dedin.", "action": "happy", "mood": 1},
                      ensure_ascii=False)


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):  # sessiz
        pass

    def _send(self, code: int, payload: dict) -> None:
        body = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _send_text(self, code: int, text: str, ctype: str) -> None:
        body = text.encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _body(self) -> dict:
        length = int(self.headers.get("Content-Length", 0))
        try:
            return json.loads(self.rfile.read(length) or b"{}")
        except json.JSONDecodeError:
            return {}

    def do_GET(self):
        path = self.path.split("?")[0]
        if path == "/search":   # SearXNG taklidi (format=json)
            from urllib.parse import parse_qs, urlparse
            q = parse_qs(urlparse(self.path).query).get("q", [""])[0]
            return self._send(200, {"query": q, "results": [
                {"title": f"{q} - Sahte Ansiklopedi", "url": "https://ornek.test/1",
                 "content": f"{q} hakkında sahte bir özet. Bu bir test sonucudur."},
                {"title": "İkinci sonuç", "url": "https://ornek.test/2", "content": "Başka bir şey."}]})
        if path == "/geo/v1/search":   # Open-Meteo geocoding taklidi
            from urllib.parse import parse_qs, urlparse
            name = parse_qs(urlparse(self.path).query).get("name", [""])[0]
            place = GEO_PLACES.get(name.replace("İ", "i").replace("I", "ı").lower())
            if place is None:
                return self._send(200, {"generationtime_ms": 0.5})   # sonuç yoksa "results" hiç gelmez
            return self._send(200, {"results": [dict(place, id=1, admin1=place["name"])], "generationtime_ms": 0.5})
        if path == "/meteo/v1/forecast":   # Open-Meteo forecast taklidi
            from urllib.parse import parse_qs, urlparse
            qs = parse_qs(urlparse(self.path).query)
            for key in ("latitude", "longitude", "current", "daily", "timezone", "forecast_days"):
                if key not in qs:
                    return self._send(400, {"error": True, "reason": f"Parameter '{key}' is missing"})
            return self._send(200, FORECAST)
        if path.startswith("/gh/repos/") and path.endswith("/releases/latest"):   # GitHub taklidi
            if not self.headers.get("User-Agent") or "github" not in self.headers.get("Accept", ""):
                return self._send(403, {"message": "Request forbidden by administrative rules."})
            repo = path[len("/gh/repos/"):-len("/releases/latest")]
            if repo not in RELEASES:
                return self._send(404, {"message": "Not Found"})
            return self._send(200, RELEASES[repo])
        if path == "/gh/download/" + SETUP_NAME:   # sürüm dosyası (GitHub yönlendirmesi gibi önce 302)
            self.send_response(302)
            self.send_header("Location", "/gh/assets/" + SETUP_NAME)
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        if path == "/gh/assets/" + SETUP_NAME:
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Length", str(len(SETUP_BYTES)))
            self.end_headers()
            self.wfile.write(SETUP_BYTES)
            return
        if path.startswith("/wiki/") and path.endswith("/w/api.php"):   # Wikipedia API taklidi
            from urllib.parse import parse_qs, urlparse
            lang = path.split("/")[2]
            qs = parse_qs(urlparse(self.path).query)
            pages = []
            if lang == "tr" and qs.get("titles", [""])[0].lower() == "oscar":
                pages = [{"index": 0, "title": "Akademi Ödülleri", "fullurl": "https://tr.wikipedia.org/wiki/Akademi_%C3%96d%C3%BClleri",
                          "extract": "Akademi Ödülleri ya da bilinen adıyla Oscar Ödülleri, her yıl Los Angeles'ta düzenlenen bir ödül törenidir."}]
            elif lang == "tr" and "2029" in qs.get("gsrsearch", [""])[0]:
                pages = [{"index": 1, "title": "2020'ler", "fullurl": "https://tr.wikipedia.org/wiki/2020%27ler",
                          "extract": "2020'ler, 1 Ocak 2020'de başlayıp 31 Aralık 2029'da sona erecek on yıldır."}]
            return self._send(200, {"batchcomplete": True, "query": {"pages": pages}} if pages else {"batchcomplete": True})
        if path == "/cal/test.ics":   # özel iCal adresi taklidi
            return self._send_text(200, TEST_ICS, "text/calendar; charset=utf-8")
        if path.startswith("/cal/"):
            return self._send_text(404, "Not Found", "text/html; charset=utf-8")
        if path == "/v1/models":
            if self.headers.get("x-api-key") not in (None, VALID_KEY):
                return self._send(401, {"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}})
            return self._send(200, {"object": "list", "data": [{"id": "sahte-model-1b"}, {"id": "sahte-model-3b"}]})
        self._send(200, {"error": f"Unexpected endpoint or method. (GET {path})"})   # LM Studio gibi

    def do_POST(self):
        path = self.path.split("?")[0]
        data = self._body()
        if path == "/v1/chat/completions":
            auth = self.headers.get("Authorization", "")
            if auth and auth != f"Bearer {VALID_KEY}":
                return self._send(401, {"error": {"message": "Incorrect API key provided"}})
            msgs = data.get("messages", [])
            steps = sum(1 for m in msgs if m.get("role") == "tool")
            user = last_user_text(msgs).lower()
            if data.get("tools") and msgs and msgs[-1].get("role") == "tool" and steps == 1                     and ("nota yaz" in user or "not al" in user) and "hatırlat" in user:
                return self._send(200, {"id": "chatcmpl-arac2", "object": "chat.completion", "choices": [{
                    "index": 0, "finish_reason": "tool_calls",
                    "message": {"role": "assistant", "content": None, "tool_calls": [{
                        "id": "call_2", "type": "function",
                        "function": {"name": "set_reminder", "arguments": json.dumps(
                            {"message": "Alışverişe git", "minutes": 30}, ensure_ascii=False)}}]}}]})
            if data.get("tools") and msgs and msgs[-1].get("role") == "tool":
                text = json.dumps({"reply": "Araç dedi ki: " + str(msgs[-1].get("content"))[:80], "action": "happy", "mood": 1},
                                  ensure_ascii=False)
            elif data.get("tools") and wanted_tool(last_user_text(msgs)):
                name, args = wanted_tool(last_user_text(msgs))
                return self._send(200, {"id": "chatcmpl-arac", "object": "chat.completion", "choices": [{
                    "index": 0, "finish_reason": "tool_calls",
                    "message": {"role": "assistant", "content": None, "tool_calls": [{
                        "id": "call_1", "type": "function",
                        "function": {"name": name, "arguments": json.dumps(args, ensure_ascii=False)}}]}}]})
            else:
                text = pet_reply(last_user_text(msgs))
            return self._send(200, {
                "id": "chatcmpl-sahte", "object": "chat.completion", "model": data.get("model", "sahte-model-1b"),
                "choices": [{"index": 0, "finish_reason": "stop", "message": {"role": "assistant", "content": text}}],
            })
        if path == "/v1/messages":
            if self.headers.get("x-api-key") != VALID_KEY:
                return self._send(401, {"type": "error", "error": {"type": "authentication_error", "message": "invalid x-api-key"}})
            if not self.headers.get("anthropic-version"):
                return self._send(400, {"type": "error", "error": {"type": "invalid_request_error", "message": "anthropic-version header is required"}})
            msgs = data.get("messages", [])
            last = msgs[-1].get("content") if msgs else ""
            if data.get("tools") and isinstance(last, list) and last and last[0].get("type") == "tool_result":
                text = json.dumps({"reply": "Araç dedi ki: " + str(last[0].get("content"))[:80], "action": "happy", "mood": 1},
                                  ensure_ascii=False)
            elif data.get("tools") and isinstance(last, str) and wanted_tool(last):
                name, args = wanted_tool(last)
                return self._send(200, {
                    "id": "msg_arac", "type": "message", "role": "assistant", "model": data.get("model"),
                    "stop_reason": "tool_use",
                    "content": [{"type": "thinking", "thinking": "", "signature": "sahte"},
                                {"type": "tool_use", "id": "toolu_1", "name": name, "input": args}]})
            else:
                text = pet_reply(last_user_text(msgs))
            return self._send(200, {
                "id": "msg_sahte", "type": "message", "role": "assistant", "model": data.get("model"),
                "stop_reason": "end_turn",
                "content": [{"type": "thinking", "thinking": ""}, {"type": "text", "text": text}],
            })
        self._send(200, {"error": f"Unexpected endpoint or method. (POST {path})"})   # LM Studio gibi


def main() -> None:
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8765
    server = ThreadingHTTPServer(("127.0.0.1", port), Handler)
    print(f"Sahte LLM sunucusu: http://127.0.0.1:{port}/v1  (Ctrl+C ile kapat)", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
