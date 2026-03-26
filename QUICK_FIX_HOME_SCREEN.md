# ✅ SIMPLE MANUAL FIX FOR HOME_SCREEN.DART

## 📍 What to Change

Open your `lib/screens/home_screen.dart` file and find **line 82-85** (around the `_Dims` class).

### Find These Lines:

```dart
  // ── Bottom zone ────────────────────────────────────────────────────────
  double get bottomH => isTablet ? 96 : (isLandscape ? 80 : 76);
  double get btnW => isTablet ? 116 : (isLandscape ? 96 : 88);
  double get btnFontSz => isTablet ? 11 : 10;
  double get btnIconSz => isTablet ? 26 : 22;
```

### Replace With These Lines:

```dart
  // ── Bottom zone ────────────────────────────────────────────────────────
  double get bottomH => isTablet ? 110 : (isLandscape ? 90 : 85);
  double get btnW => isTablet ? 140 : (isLandscape ? 110 : 100);
  double get btnFontSz => isTablet ? 14 : 12;
  double get btnIconSz => isTablet ? 34 : 28;
```

## 🎯 What This Does:

Makes your bottom action buttons **BIGGER** and **MORE USER-FRIENDLY**:

- **Button height**: +15-18% taller
- **Button width**: +20% wider  
- **Text size**: +27% larger
- **Icon size**: +27% bigger

## 📝 Step-by-Step:

1. Open `lib/screens/home_screen.dart` in your editor
2. Press `Ctrl+F` (or `Cmd+F` on Mac)
3. Search for: `double get bottomH`
4. You'll find it around line 82
5. Replace those 4 lines with the new values above
6. Save the file (`Ctrl+S`)
7. Hot reload your app (press `r` in terminal)

## ✨ Done!

Your buttons will now be much bigger and easier to use!
