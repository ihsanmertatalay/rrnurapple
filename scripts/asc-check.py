#!/usr/bin/env python3
"""Apple hesabı bağlantısını denetler (App Store Connect API).

GitHub sırlarından gelen dört değerin doğru girildiğini ve yükleme için gereken kayıtların
bulunduğunu, uzun süren derlemeye başlamadan önce doğrular. Ek paket gerektirmez (imza için
sistemdeki `openssl` kullanılır). Sır değerleri hiçbir zaman yazdırılmaz.

Ortam değişkenleri: APPLE_TEAM_ID, ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8
Çıkış kodu: 0 = yüklemeye hazır · 1 = eksik ya da hatalı bir şey var
"""
import base64
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

BUNDLE_ID = os.environ.get("APP_BUNDLE_ID", "com.nurradyo.radyo")
API = "https://api.appstoreconnect.apple.com/v1"

problems = []


def ok(text):
    print(f"  [tamam] {text}")


def bad(text):
    print(f"  [HATA]  {text}")
    problems.append(text)


def note(text):
    print(f"  [bilgi] {text}")


def b64url(data):
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def normalize_key(text):
    """Sır alanına yapıştırırken satır sonları kaybolduysa PEM biçimini onarır."""
    text = text.strip().replace("\r", "")
    match = re.search(r"-----BEGIN PRIVATE KEY-----(.*?)-----END PRIVATE KEY-----", text, re.S)
    if not match:
        return None
    body = re.sub(r"\s+", "", match.group(1))
    lines = [body[i:i + 64] for i in range(0, len(body), 64)]
    return "-----BEGIN PRIVATE KEY-----\n" + "\n".join(lines) + "\n-----END PRIVATE KEY-----\n"


def der_to_raw(der):
    """ECDSA imzasını ASN.1 (DER) biçiminden JWT'nin istediği 64 baytlık r||s biçimine çevirir."""
    if len(der) < 8 or der[0] != 0x30:
        raise ValueError("beklenmeyen imza biçimi")
    index = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    parts = []
    for _ in range(2):
        if der[index] != 0x02:
            raise ValueError("beklenmeyen imza biçimi")
        length = der[index + 1]
        value = der[index + 2:index + 2 + length]
        index += 2 + length
        parts.append(value.lstrip(b"\x00").rjust(32, b"\x00"))
    return parts[0] + parts[1]


def make_token(key_pem, key_id, issuer_id):
    now = int(time.time())
    header = {"alg": "ES256", "kid": key_id, "typ": "JWT"}
    payload = {"iss": issuer_id, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}
    signing_input = b64url(json.dumps(header, separators=(",", ":")).encode()) + "." + \
        b64url(json.dumps(payload, separators=(",", ":")).encode())
    with tempfile.TemporaryDirectory() as folder:
        path = os.path.join(folder, "key.p8")
        handle = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(handle, "w") as file:
            file.write(key_pem)
        result = subprocess.run(
            ["openssl", "dgst", "-sha256", "-sign", path],
            input=signing_input.encode(), capture_output=True,
        )
    if result.returncode != 0:
        raise ValueError("anahtar okunamadı (openssl)")
    return signing_input + "." + b64url(der_to_raw(result.stdout))


def get(token, path, params):
    url = f"{API}/{path}?{urllib.parse.urlencode(params)}"
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as error:
        try:
            body = json.load(error)
        except Exception:
            body = {}
        return error.code, body
    except (urllib.error.URLError, TimeoutError) as error:
        return 0, {"errors": [{"title": "Bağlantı kurulamadı", "detail": str(getattr(error, "reason", error))}]}


def error_text(body):
    errors = body.get("errors") or []
    return "; ".join(f"{e.get('title', '')}: {e.get('detail', '')}" for e in errors) or "ayrıntı yok"


def main():
    print("1. GitHub sırları")
    values = {}
    for name in ("APPLE_TEAM_ID", "ASC_KEY_ID", "ASC_ISSUER_ID", "ASC_KEY_P8"):
        values[name] = os.environ.get(name, "").strip()
        if values[name]:
            ok(f"{name} tanımlı")
        else:
            bad(f"{name} eksik: Settings → Secrets and variables → Actions → New repository secret")
    if problems:
        return finish()

    if not re.fullmatch(r"[A-Z0-9]{10}", values["APPLE_TEAM_ID"]):
        bad("APPLE_TEAM_ID 10 karakter (büyük harf ve rakam) olmalı")
    if not re.fullmatch(r"[A-Z0-9]{10}", values["ASC_KEY_ID"]):
        bad("ASC_KEY_ID 10 karakter (büyük harf ve rakam) olmalı")
    if not re.fullmatch(r"[0-9a-fA-F-]{36}", values["ASC_ISSUER_ID"]):
        bad("ASC_ISSUER_ID 36 karakterlik bir kimlik olmalı (ör. 12345678-abcd-…)")
    key_pem = normalize_key(values["ASC_KEY_P8"])
    if key_pem is None:
        bad("ASC_KEY_P8, .p8 dosyasının tüm içeriği olmalı (BEGIN/END PRIVATE KEY satırları dahil)")
    if problems:
        return finish()

    print("2. App Store Connect bağlantısı")
    try:
        token = make_token(key_pem, values["ASC_KEY_ID"], values["ASC_ISSUER_ID"])
    except ValueError as error:
        bad(f"ASC_KEY_P8 geçerli bir anahtar değil: {error}")
        return finish()
    status, body = get(token, "apps", {
        "filter[bundleId]": BUNDLE_ID, "fields[apps]": "name,bundleId,sku,primaryLocale", "limit": 5,
    })
    if status == 401:
        bad("Apple anahtarı kabul etmedi: Key ID, Issuer ID ve .p8 dosyası aynı anahtara ait olmalı; "
            "anahtar iptal edilmiş de olabilir")
        return finish()
    if status == 403:
        bad(f"Anahtarın yetkisi yetersiz ya da bekleyen bir sözleşme var: {error_text(body)}")
        return finish()
    if status != 200:
        bad(f"App Store Connect beklenmeyen yanıt verdi (HTTP {status}): {error_text(body)}")
        return finish()
    ok("Anahtar geçerli, App Store Connect'e bağlanıldı")

    print("3. Uygulama kaydı")
    apps = [a for a in body.get("data", []) if a.get("attributes", {}).get("bundleId") == BUNDLE_ID]
    if apps:
        attributes = apps[0]["attributes"]
        ok(f"Uygulama kaydı var: \"{attributes.get('name')}\" · dil {attributes.get('primaryLocale')} "
           f"· SKU {attributes.get('sku')}")
    else:
        bad(f"App Store Connect'te {BUNDLE_ID} için uygulama kaydı yok: Apps → + → New App "
            "(bkz. docs/APP_STORE.md, 1. bölüm 3. adım)")

    print("4. Paket kimliği ve takım")
    status, body = get(token, "bundleIds", {
        "filter[identifier]": BUNDLE_ID, "fields[bundleIds]": "name,identifier,platform,seedId", "limit": 20,
    })
    if status != 200:
        note(f"Paket kimlikleri okunamadı (HTTP {status}): {error_text(body)}")
    else:
        matches = [b for b in body.get("data", []) if b.get("attributes", {}).get("identifier") == BUNDLE_ID]
        if not matches:
            if apps:
                note("Paket kimliği listede görünmüyor; uygulama kaydı olduğu için sorun değil")
            else:
                bad(f"Paket kimliği kayıtlı değil: Identifiers → + → App IDs → {BUNDLE_ID}")
        else:
            seed = matches[0]["attributes"].get("seedId")
            ok(f"Paket kimliği kayıtlı: {BUNDLE_ID}")
            if seed and seed != values["APPLE_TEAM_ID"]:
                bad("APPLE_TEAM_ID bu paket kimliğinin takımıyla eşleşmiyor "
                    "(developer.apple.com/account → Membership details → Team ID)")
            elif seed:
                ok("APPLE_TEAM_ID paket kimliğinin takımıyla eşleşiyor")
    return finish()


def finish():
    print()
    if problems:
        print(f"Sonuç: {len(problems)} sorun var; yukarıdaki [HATA] satırlarını düzeltip yeniden çalıştırın.")
        return 1
    print("Sonuç: Apple hesabı bağlı, yüklemeye hazır.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
