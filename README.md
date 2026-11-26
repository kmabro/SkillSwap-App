# SkillSwap — Peer-to-Peer Student Skill Exchange Platform

> **Academic Project Exhibition & Production Release**  
> **Developed By:** Khan Muhammad *(Lead Full-Stack Developer)*  
> **Project Supervisor:** Engr. Umair Ayaz Kamangar *(Instructor & Project Advisor)*  
> **Live Web Application:** [https://skillswapweb.com](https://skillswapweb.com)  
> **Download Mobile App:** [`SkillSwap.apk`](SkillSwap.apk) *(Release binary in repository root)*

---

## 📖 Overview & Project Origin

**SkillSwap** is a decentralized, peer-to-peer knowledge exchange platform designed for university students: *teach what you know, learn what you need — zero monetary cost*.

The platform originated from an academic **Database Management Systems (DBMS)** project reference, originally exploring relational schema designs, entity relationships, and transactional integrity for skill-matching systems. It has since evolved into a production-grade, reactive cross-platform ecosystem built with **Flutter 3.x (Dart)**, **Cloud Firestore**, **Firebase Authentication**, **WebRTC / Jitsi Meet**, and **Cloudinary**.

---

## ✨ Key Features & Architecture

### 1. 🎯 Intelligent Reciprocal Skill Matching Engine
- **Double Coincidence of Wants**: A match only exists when Student A teaches what Student B seeks, and Student B teaches what Student A seeks.
- **Pedagogical Level Matrix**: Evaluates skill level differences ($\Delta_{\text{level}}$) to score mentor-mentee, peer-tutor, and collaborative study pairs (+10 to +30 pts).
- **Multi-Factor Compatibility Formula**: A 4-dimensional scoring model (Skill Synergy, Language Alignment, Schedule Overlap, and Community Trust) generating a transparent Match Strength (30%–99%).

### 2. 📹 Integrated 1-on-1 Video Classrooms
- Low-latency, origin-verified in-app video powered by **WebRTC / Jitsi Meet**.
- Containment iframe security allowlisting with picture-in-picture, screen sharing, and session tracking.

### 3. 💬 Real-Time Direct Messaging
- Instant peer chat with typing indicators, unread badges, and message status receipts powered by Firestore real-time snapshots.

### 4. 🛡️ Trust & Verification System
- Reciprocal 5-star ratings, peer reviews, automated 30-day stale exchange sweeps, and verified student profile completeness badges.

### 5. 🤖 AI Learning Assistant
- Conversational AI powered by Groq Llama-3 to suggest personalized skill swap curricula, study schedules, and project roadmaps.

### 6. 🌐 Cross-Platform Parity
- **Web App**: Live with responsive desktop/tablet layout at [skillswapweb.com](https://skillswapweb.com).
- **Android App**: Native release APK with full Google Play Services OAuth integration ([`SkillSwap.apk`](SkillSwap.apk)).

---

## 🛠️ Technology Stack

| Layer | Technologies |
| :--- | :--- |
| **Frontend** | Flutter 3.x (Dart), Riverpod State Management, GoRouter, Material 3 |
| **Backend & Database** | Firebase Authentication (OAuth2 Google & Email/Password), Cloud Firestore |
| **Real-Time Video** | Jitsi Meet WebRTC (Embedded Web & Mobile Launcher) |
| **Media & Storage** | Cloudinary Unsigned CDN (Zero storage cost) |
| **AI Engine** | Groq API (Llama-3.1-8B-Instant) |
| **Hosting & CDN** | Firebase Hosting (Global HTTPS CDN at `skillswapweb.com`) |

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
└── README.md                  # Project exhibition overview & documentation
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

---

## 📄 Academic & Reference Note
*This project was developed under the academic supervision of **Engr. Umair Ayaz Kamangar** as an advanced extension of coursework in database systems, distributed application architecture, and human-computer interaction.*
