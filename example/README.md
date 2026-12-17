# Adapty Recipes

Flutter recipes demo application for the local `adapty_flutter` SDK.

This app mirrors the iOS `AdaptyRecipes-SwiftUI` example:

- free and premium recipe categories;
- premium access check through the `premium` access level;
- modal and embedded Adapty Flow presentation, with the flow locales and the localization strategy editable on the profile screen;
- profile, login, logout, update, and restore actions;
- the virtual currency balances of the profile on the profile screen;
- an external attribution demo (`Send External Attribution` on the profile screen).

Before running, replace the placeholders in `lib/app/app_constants.dart`:

```dart
static const adaptyApiKey = 'YOUR_API_KEY';
static const placementId = 'YOUR_PLACEMENT_ID';
```

The flow views use the device languages as `preferredLocales` and `AdaptyUILocalizationStrategy.auto` by default; change either on the profile screen (Flow locales, Localization strategy) at runtime.

Use the Flutter version in the repository's `.fvmrc` (3.50.1), for example through `fvm flutter`: on Flutter 3.47 the iOS build fails unless the checkout directory is named `adapty_flutter`.

Then run:

```sh
flutter pub get
flutter run
```
