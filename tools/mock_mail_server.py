#!/usr/bin/env python3
"""Sahte e-posta sunucusu: gerçek hesap kullanmadan Pati'nin e-posta özelliğini test etmek için.

IMAP (127.0.0.1:1143) ve SMTP (127.0.0.1:1025), şifresiz düz bağlantı. Dış kütüphane gerekmez.
Kullanıcı: pati@ornek.test  Şifre: test-sifre

Kullanım:
    python tools/mock_mail_server.py

Gönderilen postalar bellekte tutulur; IMAP'te "SENT" ile başlayan özel bir komut yok,
testler gönderilenleri SMTP oturum sonunda sunucunun yazdığı satırdan değil, gelen kutusunu
değiştirmeden doğrular (gönderim 250 cevabıyla onaylanır).
"""
from __future__ import annotations

import base64
import socketserver
import threading

USER = "pati@ornek.test"
PASSWORD = "test-sifre"

# Okunmamış postalar (UID → başlık bloğu)
INBOX = {
    11: "From: =?UTF-8?B?QXnFn2UgWcSxbG1heg==?= <ayse@ornek.test>\r\nSubject: =?UTF-8?Q?Yar=C4=B1nki_toplant=C4=B1?=\r\nDate: Mon, 30 Nov 2026 10:00:00 +0300\r\n\r\n",
    12: "From: Okul <bilgi@okul.test>\r\nSubject: =?ISO-8859-9?Q?Karne_g=FCn=FC_=FEenli=F0i?=\r\nDate: Mon, 30 Nov 2026 11:30:00 +0300\r\n\r\n",
    13: "From: kargo@magaza.test\r\nSubject: Siparisiniz yola cikti\r\nDate: Mon, 30 Nov 2026 12:45:00 +0300\r\n\r\n",
}
SENT = []


class IMAPHandler(socketserver.StreamRequestHandler):
    def send(self, line: str) -> None:
        self.wfile.write((line + "\r\n").encode("utf-8"))

    def handle(self):
        self.send("* OK Sahte IMAP hazir")
        logged = False
        for raw in self.rfile:
            line = raw.decode("utf-8", "replace").rstrip("\r\n")
            if not line:
                continue
            tag, _, rest = line.partition(" ")
            cmd = rest.split(" ")[0].upper()
            if cmd == "LOGIN":
                parts = rest.split('"')
                ok = len(parts) >= 4 and parts[1] == USER and parts[3] == PASSWORD
                logged = ok
                self.send(f"{tag} OK giris" if ok else f"{tag} NO [AUTHENTICATIONFAILED] hatali")
            elif not logged:
                self.send(f"{tag} NO once giris yap")
            elif cmd in ("EXAMINE", "SELECT"):
                self.send(f"* {len(INBOX)} EXISTS")
                self.send(f"{tag} OK [READ-ONLY] tamam")
            elif rest.upper().startswith("UID SEARCH"):
                self.send("* SEARCH " + " ".join(str(u) for u in sorted(INBOX)))
                self.send(f"{tag} OK arama")
            elif rest.upper().startswith("UID FETCH"):
                ids = [int(x) for x in rest.split(" ")[2].split(",")]
                for n, uid in enumerate(ids, 1):
                    data = INBOX[uid].encode("latin-1" if "ISO-8859-9" in INBOX[uid] else "utf-8")
                    self.wfile.write(f"* {n} FETCH (UID {uid} BODY[HEADER.FIELDS (FROM SUBJECT DATE)] {{{len(data)}}}\r\n".encode())
                    self.wfile.write(data)
                    self.send(")")
                self.send(f"{tag} OK getirildi")
            elif cmd == "LOGOUT":
                self.send("* BYE")
                self.send(f"{tag} OK cikis")
                return
            else:
                self.send(f"{tag} BAD bilinmeyen")


class SMTPHandler(socketserver.StreamRequestHandler):
    def send(self, line: str) -> None:
        self.wfile.write((line + "\r\n").encode("utf-8"))

    def handle(self):
        self.send("220 sahte.smtp hazir")
        state, user, mail = "", "", {"to": []}
        while True:
            raw = self.rfile.readline()
            if not raw:
                return
            line = raw.decode("utf-8", "replace").rstrip("\r\n")
            if state == "user":
                user = base64.b64decode(line).decode()
                state = "pass"
                self.send("334 UGFzc3dvcmQ6")
                continue
            if state == "pass":
                ok = user == USER and base64.b64decode(line).decode() == PASSWORD
                state = "auth" if ok else ""
                self.send("235 tamam" if ok else "535 hatali")
                continue
            if state == "data":
                if line == ".":
                    SENT.append(mail)
                    self.send("250 kuyrukta")
                    state = "auth"
                    mail = {"to": []}
                else:
                    mail.setdefault("lines", []).append(line)
                continue
            up = line.upper()
            if up.startswith("EHLO"):
                self.send("250-sahte.smtp")
                self.send("250 AUTH LOGIN")
            elif up == "AUTH LOGIN":
                state = "user"
                self.send("334 VXNlcm5hbWU6")
            elif up.startswith("MAIL FROM") and state == "auth":
                self.send("250 ok")
            elif up.startswith("RCPT TO") and state == "auth":
                mail["to"].append(line[8:])
                self.send("250 ok")
            elif up == "DATA" and state == "auth":
                state = "data"
                self.send("354 yaz")
            elif up == "QUIT":
                self.send("221 hosca kal")
                return
            else:
                self.send("530 once giris yap")


def main() -> None:
    socketserver.ThreadingTCPServer.allow_reuse_address = True
    imap = socketserver.ThreadingTCPServer(("127.0.0.1", 1143), IMAPHandler)
    smtp = socketserver.ThreadingTCPServer(("127.0.0.1", 1025), SMTPHandler)
    threading.Thread(target=smtp.serve_forever, daemon=True).start()
    print("Sahte e-posta sunucusu: IMAP 127.0.0.1:1143, SMTP 127.0.0.1:1025 (Ctrl+C ile kapat)", flush=True)
    try:
        imap.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
