# SkillSwap — Peer-to-Peer Student Skill Exchange Platform

> **Live Web Application:** [https://skillswap-app-afb86.web.app](https://skillswap-app-afb86.web.app)  
> **Download Mobile App:** [SkillSwap.apk](https://github.com/kmabro/SkillSwap-App/blob/main/SkillSwap.apk) *(Release binary in repository root)*

---

## 📖 Overview

**SkillSwap** is a peer-to-peer skill-exchange platform: *teach what you know, learn what you need — zero monetary cost*.

Built as a modern, reactive cross-platform application with **Flutter 3.x (Dart)**, **Cloud Firestore**, **Firebase Authentication**, **WebRTC / Jitsi Meet**, and **Cloudinary**, SkillSwap enables students and lifelong learners to collaborate, schedule interactive sessions, and trade skills seamlessly across mobile and web.

---

## ✨ Key Features

### 1. 👥 Smart Mutual Skill Matching
- **Double Coincidence of Wants**: Automatically pairs users when User A teaches what User B wants, and User B teaches what User A wants.
- **Multi-Factor Scoring**: Evaluates level differences, language alignment, schedule availability, and trust scores to generate an accurate match percentage.

### 2. 💬 Real-Time Messaging
- Low-latency encrypted direct chat with presence indicators, typing status, and read receipts.
- Background notifications and offline message synchronization powered by Cloud Firestore real-time streams.

### 3. 📺 Interactive Learning Sessions
- In-app 1-on-1 HD video classrooms powered by **WebRTC / Jitsi Meet**.
- Secure iframe containment, screen sharing, and automated session completion tracking.

### 4. 🤝 Skill Exchange Requests & Counter-Offers
- Complete exchange negotiation workflow: send exchange proposals, submit counter-offers with preferred dates and skills, and mutually accept.
- Automated safeguards and sweeps to close inactive or stale requests.

### 5. ⭐ Ratings & Reviews
- Two-way post-session reviews with star ratings (1–5★) and written feedback.
- Public reputation scores and profile completeness badges to foster community trust.

### 6. 🤖 AI Assistant – Skilly
- Integrated conversational assistant powered by Groq Llama-3.
- Generates custom study plans, recommends skill roadmaps, and helps draft exchange goals.

### 7. 🛡️ Dedicated Admin Dashboard
- Comprehensive admin portal to manage platform settings, verify skills, inspect exchange reports, and moderate community activity.

---

## 🛠️ Technology Stack

| Layer | Technologies |
| :--- | :--- |
| **Frontend** | Flutter 3.x (Dart), Riverpod State Management, GoRouter, Material 3 |
| **Backend & Database** | Firebase Authentication (OAuth2 Google & Email/Password), Cloud Firestore |
| **Real-Time Video** | Jitsi Meet WebRTC (Embedded Web & Mobile Launcher) |
| **Media & Storage** | Cloudinary Unsigned CDN (Zero storage cost) |
| **AI Engine** | Groq API (Llama-3.1-8B-Instant) |
| **Hosting & CDN** | Firebase Hosting (Global HTTPS CDN at `skillswap-app-afb86.web.app`) |

---

## 📁 Repository Structure

```text
├── SkillSwap.apk              # Production release Android APK (Ready to install)
├── docs/                      # Architectural documentation & migration audits
│   ├── FLUTTER_FIREBASE_MIGRATION.md
│   └── PROJECT_REVIEW.md
├── mobile/                    # Complete Flutter cross-platform source code
│   ├── lib/
│   │   ├── core/              # Theme, router, security utils, configs
│   │   ├── domain/            # Models, enums, matching engine logic
│   │   ├── features/          # UI feature screens (Matching, Requests, Sessions, Chat, Profile)
│   │   └── services/          # Firebase repositories & Cloudinary client
│   ├── web/                   # Web application entry point (index.html with Google OAuth)
│   ├── firestore.rules        # Production Firestore security rules
│   └── firebase.json          # Firebase Hosting and Emulator configurations
├── tools/                     # Support services & relay tools
│   └── email-service/         # Push & email notification service
└── README.md                  # Project overview & documentation
```

---

## 🚀 Getting Started (Local Development)

### Prerequisites
- [Flutter SDK](https://docs.flutter.dev/get-started/install) (3.24+ recommended)
- Android Studio / VS Code with Flutter extension
- Firebase CLI (`npm install -g firebase-tools`)

### Quick Start
```bash
# 1. Clone repository
git clone https://github.com/kmabro/SkillSwap-App.git
cd "SkillSwap-App/mobile"

# 2. Install Flutter dependencies
flutter pub get

# 3. Run static analysis & test suite (100% passing)
flutter analyze
flutter test

# 4. Run application
flutter run
```
