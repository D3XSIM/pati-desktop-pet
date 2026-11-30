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

import json
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

VALID_KEY = "test-key"


def last_user_text(messages: list) -> str:
    for m in reversed(messages):
        if m.get("role") == "user":
            content = m.get("content", "")
            return content if isinstance(content, str) else json.dumps(content)
    return ""


def wanted_tool(user_text: str):
    """Araç tanımları gönderildiyse, mesaja göre çağrılacak sahte araç."""
    t = user_text.lower()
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
