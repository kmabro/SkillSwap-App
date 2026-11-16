"""
SkillSwap services proxy — a tiny authenticated server for the things a
client app must never do itself: sending email (SMTP) and pushing FCM
notifications to users whose app is closed.

WHY THIS EXISTS
---------------
The app must never embed the Gmail app password: anyone can decompile an APK
and extract it, handing over the whole inbox. Instead this ~120-line server
holds the credentials in ITS environment and exposes one authenticated
endpoint the app calls over HTTPS. Firebase Auth already sends the
verification and password-reset emails by itself — this service covers the
lifecycle emails Firebase does not send (welcome, account deleted, …).

PUSH DISPATCH (app closed)
--------------------------
The app writes in-app notification docs to Firestore and calls
POST /api/push/send with the same shared API key; this server looks up the
recipient's fcmToken (Firestore, via firebase-admin) and delivers through
the FCM HTTP API. Setup: create a service account (Firebase Console →
Project settings → Service accounts → Generate new private key), save the
JSON next to this file as service-account.json, and
    pip install -r requirements.txt   (adds firebase-admin)

RUN IT FREE
-----------
Locally:
    cd tools/email-service
    python -m venv .venv && .venv/Scripts/activate     (Windows)
    pip install -r requirements.txt
    set EMAIL_API_KEY=pick-a-long-random-string        (Windows cmd)
    set SMTP_PASSWORD=the-16-char-gmail-app-password
    python server.py                                   → http://localhost:8081

Free hosting (Render free tier works well — the old web app used it):
    create a Web Service from this folder,
    build:  pip install -r requirements.txt
    start:  gunicorn server:app --bind 0.0.0.0:$PORT
    env:    EMAIL_API_KEY, SMTP_PASSWORD  (SMTP_USER optional, see below)

Then put the base URL + the same API key into the app:
    mobile/lib/core/config/app_config_values.dart
      → emailApiBaseUrl  = 'https://your-host'
      → emailApiKey      = the same long random string

GMAIL SETUP
-----------
Use an App Password, not the account password:
    Google Account → Security → 2-Step Verification → App passwords.
The sender address is fixed to the Gmail account you authenticate as
(skillswap.support0@gmail.com).
"""

import hashlib
import hmac
import html
import os
import re
import smtplib
import time
from collections import deque
from email.message import EmailMessage

from flask import Flask, jsonify, request

SMTP_HOST = os.environ.get("SMTP_HOST", "smtp.gmail.com")
SMTP_PORT = int(os.environ.get("SMTP_PORT", "587"))
SMTP_USER = os.environ.get("SMTP_USER", "skillswap.support0@gmail.com")
SMTP_PASSWORD = os.environ.get("SMTP_PASSWORD", "")
EMAIL_API_KEY = os.environ.get("EMAIL_API_KEY", "")

# Set to "1" to allow the `generic` template (arbitrary body). It is an open
# relay otherwise: anyone with the app's shared key could mail anything to
# anyone from your Gmail account. Keep it off in production.
ALLOW_GENERIC_EMAIL = os.environ.get("ALLOW_GENERIC_EMAIL", "0") == "1"

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")

app = Flask(__name__)
# Refuse oversized bodies before they are parsed (defence against memory
# exhaustion on the free tier).
app.config["MAX_CONTENT_LENGTH"] = 64 * 1024

# Naive per-IP rate limit: 10 sends per minute. Enough for lifecycle events,
# cheap protection if the shared key ever leaks.
_send_times: dict[str, deque[float]] = {}
RATE_WINDOW, RATE_MAX = 60.0, 10
_MAX_TRACKED_IPS = 2048


def _rate_limited(ip: str) -> bool:
    now = time.time()
    # Bound the table so a spray of source addresses cannot grow it forever.
    if ip not in _send_times and len(_send_times) >= _MAX_TRACKED_IPS:
        _send_times.clear()
    window = _send_times.setdefault(ip, deque())
    while window and window[0] < now - RATE_WINDOW:
        window.popleft()
    if len(window) >= RATE_MAX:
        return True
    window.append(now)
    return False


def _key_matches(provided: str) -> bool:
    """Constant-time comparison — `!=` leaks the key byte by byte."""
    return hmac.compare_digest(
        hashlib.sha256(provided.encode()).digest(),
        hashlib.sha256(EMAIL_API_KEY.encode()).digest(),
    )


def _require_auth():
    if not EMAIL_API_KEY or not SMTP_PASSWORD:
        return (
            jsonify(error="Server not configured: set EMAIL_API_KEY and "
                          "SMTP_PASSWORD environment variables."),
            503,
        )
    provided = request.headers.get("X-API-Key", "")
    if not _key_matches(provided):
        return jsonify(error="Unauthorized"), 401
    return None


def _email_html(title, name, body_lines):
    """Faithful port of the original DBMS project's build_email_html.

    Every interpolated value is HTML-escaped: `name` comes straight from the
    client, so an unescaped display name (or a `generic` body) could inject
    markup and links into mail sent from our own address.
    """
    title = html.escape(title)
    name = html.escape(name)
    body_html = "".join(
        f'<p style="margin: 0 0 14px; color: #1f2937; font-size: 15px; '
        f'line-height: 1.6;">{html.escape(line)}</p>'
        for line in body_lines
    )
    return (
        '<body style="margin: 0; padding: 24px; background: #f3f4f6; '
        'font-family: Segoe UI, Arial, sans-serif;">'
        '<table role="presentation" width="100%" cellspacing="0" '
        'cellpadding="0" border="0">'
        '<tr><td align="center">'
        '<table role="presentation" width="100%" cellspacing="0" '
        'cellpadding="0" border="0" '
        'style="max-width: 600px; background: #ffffff; border-radius: 8px;">'
        '<tr>'
        '<td style="padding: 22px 24px; text-align: center; '
        'background: #7B16D1; border-radius: 8px 8px 0 0;">'
        '<div style="font-size: 24px; font-weight: 800; color: #ffffff;">'
        'SkillSwap</div>'
        '</td></tr>'
        '<tr>'
        '<td style="padding: 22px 24px 24px;">'
        f'<h2 style="margin: 0 0 14px; color: #7B16D1; font-size: 18px; '
        f'line-height: 1.3;">{title}</h2>'
        f'<p style="margin: 0 0 14px; color: #1f2937; font-size: 15px; '
        f'line-height: 1.6;">Hello {name},</p>'
        f'{body_html}'
        '</td></tr></table></td></tr></table></body>'
    )


def _plain(title, name, body_lines):
    return f"Hello {name},\n\n" + "\n".join(body_lines)


TEMPLATES = {
    "welcome": {
        "subject": "Welcome to SkillSwap, {name} — let's get swapping!",
        "title": "Welcome",
        "lines": [
            "Welcome to SkillSwap!",
            "Your account has been successfully verified. You can now log "
            "in and start exploring skill exchanges, connect with others, "
            "and grow your expertise.",
        ],
    },
    "account_deleted": {
        "subject": "Your SkillSwap account has been deleted, {name}",
        "title": "Account Deleted",
        "lines": [
            "Your SkillSwap account has been successfully deleted.",
            "Thank you for using SkillSwap.",
        ],
    },
    "generic": {
        "subject": "A message from SkillSwap",
        "title": "SkillSwap",
        "lines": [],
    },
}


@app.get("/health")
def health():
    return jsonify(ok=True, configured=bool(EMAIL_API_KEY and SMTP_PASSWORD))


@app.post("/api/email/send")
def send_email():
    unauthorized = _require_auth()
    if unauthorized:
        return unauthorized
    if _rate_limited(request.remote_addr or "?"):
        return jsonify(error="Rate limit exceeded"), 429

    data = request.get_json(silent=True) or {}
    to = (data.get("to") or "").strip()
    template = (data.get("template") or "").strip()
    name = (data.get("name") or "there").strip()
    username = (data.get("username") or "").strip()
    body = (data.get("body") or "").strip()

    if not EMAIL_RE.match(to):
        return jsonify(error="Invalid recipient address"), 400
    if template not in TEMPLATES:
        return jsonify(
            error=f"Unknown template '{template}'. "
                  f"Valid: {', '.join(sorted(TEMPLATES))}"), 400
    if template == "generic":
        if not ALLOW_GENERIC_EMAIL:
            # The shared key ships inside the APK, so an enabled `generic`
            # template turns this endpoint into an open relay for phishing
            # from the SkillSwap Gmail address.
            return jsonify(error="generic template is disabled on this "
                                 "server"), 403
        if not body:
            return jsonify(error="generic template requires 'body'"), 400

    spec = TEMPLATES[template]
    lines = [body] if template == "generic" else spec["lines"]
    msg = EmailMessage()
    msg["From"] = f"SkillSwap <{SMTP_USER}>"
    msg["To"] = to
    msg["Subject"] = spec["subject"].format(name=name)
    msg.set_content(_plain(spec["title"], name, lines))
    msg.add_alternative(_email_html(spec["title"], name, lines), subtype="html")

    try:
        with smtplib.SMTP(SMTP_HOST, SMTP_PORT, timeout=20) as smtp:
            smtp.starttls()
            smtp.login(SMTP_USER, SMTP_PASSWORD)
            smtp.send_message(msg)
    except Exception as exc:  # noqa: BLE001 — never leak SMTP internals
        app.logger.error("SMTP send failed: %s", type(exc).__name__)
        return jsonify(error="Failed to send email — check server logs"), 502

    return jsonify(ok=True)


# ─────────────────────────────────────────────── push dispatch (FCM) ──

_fcm_messaging = None
_fcm_init_error = None


def _fcm():
    """Lazily initialise firebase-admin; returns the messaging handle or
    None (with the reason logged) when no service account is configured."""
    global _fcm_messaging, _fcm_init_error
    if _fcm_messaging is not None or _fcm_init_error is not None:
        return _fcm_messaging
    try:
        import firebase_admin
        from firebase_admin import credentials, messaging  # noqa: F401

        cred_path = os.environ.get("FIREBASE_SERVICE_ACCOUNT",
                                   "service-account.json")
        if not os.path.exists(cred_path):
            _fcm_init_error = f"service account file not found: {cred_path}"
            return None
        cred = credentials.Certificate(cred_path)
        firebase_admin.initialize_app(cred)
        from firebase_admin import messaging as m
        _fcm_messaging = m
        return _fcm_messaging
    except Exception as exc:  # noqa: BLE001
        _fcm_init_error = f"{type(exc).__name__}: {exc}"
        return None


def _fcm_token_for(db, to_uid):
    doc = db.collection("users").document(to_uid).get()
    if not doc.exists:
        return None
    token = (doc.to_dict() or {}).get("fcmToken")
    return token if isinstance(token, str) and token else None


def _fcm_send(messaging, token, title, body, route):
    data = {"route": route} if route else {}
    messaging.send(
        messaging.Message(
            notification=messaging.Notification(title=title[:120],
                                                body=body[:240]),
            token=token,
            data=data,
            android=messaging.AndroidConfig(
                priority="high",
                notification=messaging.AndroidNotification(
                    channel_id="skillswap_default"),
            ),
        )
    )


@app.post("/api/push/send")
def push_send():
    unauthorized = _require_auth()
    if unauthorized:
        return unauthorized

    messaging = _fcm()
    if messaging is None:
        return (jsonify(error="Push not configured on the server — "
                               f"{_fcm_init_error}"),
                503)

    data = request.get_json(silent=True) or {}
    to_uid = (data.get("toUid") or "").strip()
    title = (data.get("title") or "SkillSwap").strip()
    body = (data.get("body") or "").strip()
    route = (data.get("route") or "").strip()
    if not to_uid:
        return jsonify(error="toUid is required"), 400

    from firebase_admin import firestore
    db = firestore.client()
    token = _fcm_token_for(db, to_uid)
    if token is None:
        # Not an error: the recipient simply has no registered device.
        return jsonify(ok=True, delivered=False, reason="no device token")

    try:
        _fcm_send(messaging, token, title, body, route)
    except messaging.UnregisteredError:
        return jsonify(ok=True, delivered=False, reason="stale token")
    except Exception as exc:  # noqa: BLE001
        app.logger.error("FCM send failed: %s", type(exc).__name__)
        return jsonify(error="Failed to deliver push — check server logs"), 502
    return jsonify(ok=True, delivered=True)


def _require_admin():
    """Verify the caller is a signed-in SkillSwap admin.

    The shared `X-API-Key` alone is NOT authorization: it is compiled into the
    APK, so any user who unpacks the app could otherwise broadcast push
    notifications to every device on the platform. Here we additionally verify
    a Firebase ID token and look up the caller's role in Firestore.
    """
    unauthorized = _require_auth()
    if unauthorized:
        return unauthorized

    header = request.headers.get("Authorization", "")
    if not header.startswith("Bearer "):
        return jsonify(error="Admin authorization required"), 401
    id_token = header[len("Bearer "):].strip()

    try:
        import firebase_admin
        from firebase_admin import auth as admin_auth, firestore
        if not firebase_admin._apps:  # noqa: SLF001 — library has no public check
            return jsonify(error="Server has no Firebase service account"), 503
        decoded = admin_auth.verify_id_token(id_token, check_revoked=True)
        uid = decoded.get("uid") or decoded.get("sub")
        role = (
            firestore.client().collection("users").document(uid).get().to_dict()
            or {}
        ).get("role")
        if role not in ("admin", "super_admin"):
            return jsonify(error="Admin authorization required"), 403
    except Exception as exc:  # noqa: BLE001 — never leak token/verification detail
        app.logger.warning("Admin token rejected: %s", type(exc).__name__)
        return jsonify(error="Admin authorization required"), 401
    return None


@app.post("/api/push/broadcast")
def push_broadcast():
    """Admin push-broadcast to every registered device."""
    unauthorized = _require_admin()
    if unauthorized:
        return unauthorized

    messaging = _fcm()
    if messaging is None:
        return (jsonify(error="Push not configured on the server — "
                               f"{_fcm_init_error}"),
                503)

    data = request.get_json(silent=True) or {}
    title = (data.get("title") or "SkillSwap").strip()
    body = (data.get("body") or "").strip()
    route = (data.get("route") or "").strip()
    if not body:
        return jsonify(error="body is required"), 400

    from firebase_admin import firestore
    db = firestore.client()
    tokens = []
    for doc in db.collection("users").limit(10000).stream():
        token = (doc.to_dict() or {}).get("fcmToken")
        if isinstance(token, str) and token:
            tokens.append(token)
    if not tokens:
        return jsonify(ok=True, delivered=0)

    # FCM batches accept up to 500 tokens per call.
    sent = 0
    for i in range(0, len(tokens), 500):
        chunk = tokens[i:i + 500]
        try:
            response = messaging.send_each_for_multicast(
                messaging.MulticastMessage(
                    notification=messaging.Notification(title=title[:120],
                                                        body=body[:240]),
                    tokens=chunk,
                    data={"route": route} if route else {},
                )
            )
            sent += response.success_count
        except Exception as exc:  # noqa: BLE001
            app.logger.error("FCM broadcast failed: %s", type(exc).__name__)
            return jsonify(error="Broadcast partially failed"), 502
    return jsonify(ok=True, delivered=sent)


if __name__ == "__main__":
    # Dev server only; production hosting should use gunicorn (see header).
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8081")))
