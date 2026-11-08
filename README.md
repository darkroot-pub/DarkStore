# DarkStore (Flutter)

Community Android app store by **DarkRoot Team**.

## User app — no Admin panel

Bottom navigation: **Games · Apps · My Library · Chat · Profile**

### Features
- Home with banners, categories, Recommended / Popular / Top Free
- Search, app details, real APK download + install
- Notifications (`/notices`)
- Chat inbox (`/userChats`) when signed in
- Library (downloads)
- Settings + Premium benefits (user-facing)
- Firebase Auth (email + guest)
- Light teal UI matching DarkStore design

### Not included
- Admin dashboard / approval / moderation UI

### Firebase
- Project: `dark-store-6836d`
- Paths: `/apps`, `/reviews`, `/banners`, `/notices`, `/userChats`, `/users`

### Build
```bash
flutter pub get
flutter test
flutter build apk --release
```

GitHub Actions: `.github/workflows/build-apk.yml`

## Kotlin parity (user app)

- **DarkStoreUpdate** force/optional self-update dialog
- **Banners** with targetType app/link
- **Notices** from RTDB + FCM push → in-app list
- **App videoUrl** trailer (YouTube / direct) on details
- **app_policy** terms acceptance on first launch
- Chat inbox, library downloads, reviews, auth
- **No admin panel**

## Google Sign-In setup
1. Firebase Console → Authentication → Sign-in method → enable **Google**.
2. Add your app SHA-1 (debug & release) under Project settings → Your apps.
   ```bash
   keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android
   ```
3. `google-services.json` already includes OAuth clients for `com.darkstore.darkroot`.
