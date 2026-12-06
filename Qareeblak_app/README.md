# Qareeblak Flutter App (`Qareeblak_app`)

Standalone RTL Arabic Flutter 3.50 client migrating all Customer, Service Provider, Halan Partner (Owner / Supervisor / Courier), and Super Admin roles for **قريبلك**.

## Requirements
- Flutter 3.50+ (`Dart ^3.14.2`)
- Backend server running from `../server/` (default port `5000`)

## Running Locally

### Windows Desktop / Web / Local Backend
```powershell
flutter pub get
flutter run -d windows --dart-define=API_URL=http://localhost:5000/api --dart-define=SOCKET_URL=http://localhost:5000
```

### Android Emulator (`10.0.2.2`)
```powershell
flutter run --dart-define=API_URL=http://10.0.2.2:5000/api --dart-define=SOCKET_URL=http://10.0.2.2:5000
```

### Physical Device (LAN IP)
Replace `192.168.1.X` with your host machine IPv4 address:
```powershell
flutter run --dart-define=API_URL=http://192.168.1.X:5000/api --dart-define=SOCKET_URL=http://192.168.1.X:5000
```

### Production Build
```powershell
flutter build apk --release --dart-define=API_URL=https://api.qareeblak.com/api --dart-define=SOCKET_URL=https://api.qareeblak.com
```

## Android Release Signing & Push Setup
1. Copy `android/key.properties.example` to `android/key.properties` and point `storeFile` to your `.jks` keystore (never commit secrets).
2. To enable native Firebase Cloud Messaging (`FCM`), place `google-services.json` in `android/app/` (and `GoogleService-Info.plist` in `ios/Runner/`). The app already includes `PushNotificationService` (`lib/core/notifications/push_notification_service.dart`), which operates safely with Socket.io notifications when Firebase files are absent.

## Verification
```powershell
flutter analyze
flutter test
```
