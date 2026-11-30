#!/usr/bin/env python3
"""GitHub deposunda etiketleri, milestone'ları ve yol haritası issue'larını oluşturur.

Varsayılan olarak HİÇBİR ŞEY değiştirmez, yalnızca ne yapacağını yazar.
Gerçekten uygulamak için --apply ekle. GitHub CLI (gh) ile oturum açık olmalı.

  python tools/github_setup.py --repo KULLANICI/pati-desktop-pet            (önizleme)
  python tools/github_setup.py --repo KULLANICI/pati-desktop-pet --apply    (uygula)

Aynı adda etiket/milestone/issue varsa atlanır; tekrar çalıştırmak güvenlidir.
"""
from __future__ import annotations

import json
import subprocess
import sys

LABELS = [
    ("bug", "d73a4a", "Bir şey beklendiği gibi çalışmıyor"),
    ("enhancement", "a2eeef", "Yeni özellik ya da iyileştirme"),
    ("good first issue", "7057ff", "Yeni başlayanlar için uygun"),
    ("pet-pack", "f9a8d4", "Karakter paketleri ve çizimler"),
    ("brain", "c5def5", "Yapay zekâ, sağlayıcılar, sohbet"),
    ("ui", "fef2c0", "Menüler, pencereler, konuşma balonu"),
    ("docs", "0075ca", "Dokümantasyon"),
    ("release", "0e8a16", "Sürüm ve dağıtım"),
]

MILESTONES = [
    ("v1.0.0 Yayın", "İlk herkese açık sürüm: Kuki ve Nane, yapay zekâ bağlantısı, Windows/Linux/macOS paketleri."),
    ("v1.1 Daha canlı", "Yeni pozlar, sesler, çoklu monitör ve küçük iyileştirmeler."),
]

ISSUES = [
    # (başlık, milestone, etiketler, açıklama)
    ("Gerçek bir yerel modelle (LM Studio) elle test", "v1.0.0 Yayın", ["brain", "release"],
     "LM Studio'da küçük bir model (ör. Qwen2.5 1.5B Instruct) ile sohbet, kendiliğinden yorum ve "
     "'Bağlantıyı test et' butonunu dene. Sonuçları bu issue'ya yaz."),
    ("İlk sürüm: v1.0.0 tag'i ve Release", "v1.0.0 Yayın", ["release"],
     "`git tag v1.0.0 && git push origin v1.0.0` ile Release iş akışını çalıştır; Windows, Linux ve macOS "
     "zip'lerini indirip başka bir bilgisayarda dene."),
    ("Kuki ve Nane için üzgün poz", "v1.1 Daha canlı", ["pet-pack", "good first issue"],
     "Acıkınca ve yalnız kalınca kullanılacak üzgün pozları çiz, `art/<id>/` altına ekle ve `pack.json` içinde "
     "`sad` animasyonuna bağla."),
    ("Kuki için tek patiyle el sallama pozu", "v1.1 Daha canlı", ["pet-pack", "good first issue"],
     "Şu an Kuki selam verirken iki kolunu birden kaldırıyor. Tek patiyle el sallayan bir poz ekle."),
    ("Ses efektleri (havlama, rawr, adım sesi)", "v1.1 Daha canlı", ["enhancement"],
     "Kısa, isteğe bağlı ses efektleri. Ayarlardan kapatılabilmeli ve varsayılan ses düşük olmalı."),
    ("Çoklu monitör desteği", "v1.1 Daha canlı", ["enhancement"],
     "Pati şu an yalnızca ana ekranda yaşıyor. Ekranlar arasında yürüyebilsin ya da hangi ekranda duracağı seçilebilsin."),
    ("Diğer pencerelerin üstüne oturma", "v1.1 Daha canlı", ["enhancement"],
     "Windows'ta açık pencerelerin konumlarını okuyup Pati'nin başlık çubuklarının üstüne çıkabilmesi."),
    ("İngilizce arayüz", "v1.1 Daha canlı", ["ui", "good first issue"],
     "Menü ve pencere metinlerini Godot çeviri sistemine (TranslationServer) taşı, İngilizce çeviriyi ekle."),
    ("Linux/macOS'ta görev çubuğundan gizleme", "v1.1 Daha canlı", ["enhancement"],
     "Windows'ta WS_EX_TOOLWINDOW ile yapılıyor. Linux'ta _NET_WM_STATE_SKIP_TASKBAR, macOS'ta LSUIElement araştırılmalı."),
]


def gh(args, apply):
    print(("  > " if apply else "  (önizleme) ") + "gh " + " ".join(a if " " not in a else f'"{a}"' for a in args))
    if not apply:
        return ""
    r = subprocess.run(["gh", *args], capture_output=True, text=True, encoding="utf-8")
    if r.returncode != 0:
        print("    hata:", r.stderr.strip()[:300])
    return r.stdout


def existing(repo, kind):
    r = subprocess.run(["gh", "api", f"repos/{repo}/{kind}?per_page=100&state=all"],
                       capture_output=True, text=True, encoding="utf-8")
    if r.returncode != 0:
        return set()
    key = "name" if kind == "labels" else "title"
    return {item[key] for item in json.loads(r.stdout or "[]")}


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if "--repo" not in sys.argv:
        print(__doc__)
        sys.exit(1)
    repo = sys.argv[sys.argv.index("--repo") + 1]
    apply = "--apply" in sys.argv
    have_labels = existing(repo, "labels")
    have_ms = existing(repo, "milestones")
    have_issues = existing(repo, "issues")

    print("Etiketler:")
    for name, color, desc in LABELS:
        if name in have_labels:
            gh(["label", "edit", name, "--repo", repo, "--color", color, "--description", desc], apply)
        else:
            gh(["label", "create", name, "--repo", repo, "--color", color, "--description", desc], apply)

    print("Milestone'lar:")
    for title, desc in MILESTONES:
        if title in have_ms:
            print("  (var, atlandı)", title)
            continue
        gh(["api", f"repos/{repo}/milestones", "-f", f"title={title}", "-f", f"description={desc}"], apply)

    print("Issue'lar:")
    for title, ms, labels, body in ISSUES:
        if title in have_issues:
            print("  (var, atlandı)", title)
            continue
        args = ["issue", "create", "--repo", repo, "--title", title, "--body", body, "--milestone", ms]
        for lb in labels:
            args += ["--label", lb]
        gh(args, apply)

    if not apply:
        print("\nHiçbir şey değiştirilmedi. Uygulamak için --apply ekle.")


if __name__ == "__main__":
    main()
