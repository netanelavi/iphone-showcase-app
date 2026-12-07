# iphone-showcase

אפליקציית "הדגמת יכולות" לאייפון 17 Pro Max.

- הריפו מיועד להיות ציבורי: בלי שמות, מיילים, נתיבים מקומיים או פרטים מזהים, גם לא ב-commit.

- אין Mac: הבנייה רק ב-GitHub Actions (`.github/workflows/build.yml`), ההתקנה עם Sideloadly.
- `Showcase.xcodeproj` וקבצי `Info.plist` נוצרים מ-`project.yml` (XcodeGen). לא עורכים אותם.
- בנייה ירוקה מוכיחה רק שהקוד מתקמפל. "עובד" רק אחרי ניסיון בטלפון אמיתי.
- Apple ID חינמי: אין NFC, Push, Siri, iCloud ([טבלת Apple](https://developer.apple.com/help/account/reference/supported-capabilities-ios)).
- התקנה בטלפון: `python scripts/install.py` (טלפון מחובר, Sideloadly רץ), לא דרך החלון.
- משימות: `docs/tasks.md`.
