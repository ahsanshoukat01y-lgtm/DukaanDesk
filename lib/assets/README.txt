DukaanDesk Logo Update

Files in this bundle:
- main.dart: latest recovered-profile version with login branding and sidebar logo replaced.
- assets/images/dukaandesk_logo.png: full logo for login screen.
- assets/images/dukaandesk_icon.png: square shop emblem for sidebar.

Apply carefully:
1) Back up your existing lib/main.dart.
2) Copy this main.dart to lib/main.dart (replace existing).
3) Copy the assets folder into your project root, merging into any existing assets folder.
4) In pubspec.yaml, under flutter:, add (or merge) the assets declaration:

  assets:
    - assets/images/

Do not create a second flutter: section or duplicate assets declaration.
5) Run flutter pub get, then flutter analyze. If analyze is clean, build web and deploy.

This patch changes only the login branding and sidebar branding in main.dart; it does not alter Firebase, account logic, or shop data handling. It does not yet update web favicon, PWA manifest icons, or platform launcher icons.
