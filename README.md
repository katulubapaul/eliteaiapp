# AI POWERED MENTAL HEALTH THERAPEUTIC SUPPORT APPLICATION

## Problem
Uganda faces a critical mental health care gap where rising psychological distress and suicide risks remain undetected and untreated due to limited access to timely, affordable, personalized, and technology-supported mental health services.

## Solution
An AI-powered mental health chatbot that leverages machine learning to analyze user conversations, provide personalized emotional support, detect early signs of mental health risks, and facilitate timely escalation to professional human therapists when necessary.

---

## Setup Instructions

Follow these steps to run the application on your local machine:

### Prerequisites
- **Flutter SDK**: Make sure you have Flutter installed (version 3.10.8 or later). [Install Flutter](https://docs.flutter.dev/get-started/install)
- **Dart SDK**: Bundled with Flutter.
- **Git**: To clone the repository.
- **Firebase Account**: Required if you wish to configure your own Firebase project (optional for initial UI testing, but necessary for full functionality).

### 1. Clone the Repository
```bash
git clone <your-repository-url>
cd eliteaiapp
```

### 2. Install Dependencies
Fetch the required Flutter packages by running:
```bash
flutter pub get
```

### 3. Environment Setup (Secrets)
This project uses the `flutter_dotenv` package to manage sensitive API keys securely.

1. Locate the `.env.example` file in the root directory.
2. Create a copy of `.env.example` and rename it to `.env`.
3. Open the `.env` file and replace the placeholder values with your actual API keys:
   - `GEMINI_API_KEY`: Get this from [Google AI Studio](https://aistudio.google.com/).
   - `TURN_TOKEN_ID` & `SIGNALING_API_TOKEN`: Get these from your Cloudflare account (used for WebRTC signaling).

### 4. Run the Application
Connect a device or start an emulator/simulator, then run:
```bash
flutter run
```

### Note on Firebase Configuration
The project is already configured with Firebase (`lib/firebase_options.dart`). If you want to use your own Firebase backend to access the database and authentication features natively, you will need to:
1. Create a project in the Firebase Console.
2. Install the [FlutterFire CLI](https://firebase.google.com/docs/flutter/setup).
3. Run `flutterfire configure` to generate a new `firebase_options.dart` file for your own project.
