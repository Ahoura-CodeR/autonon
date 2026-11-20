# وضعیت تحویل (به‌روز بعد از گام ۶)

پرامپت اصلی: `HANDOFF_PROMPT.md` (کنار این پروژه). Godot در نشست‌های قبلی نصب نبود، پس **هیچ‌کدام از تغییرهای گام ۲ تا ۶ اجرا نشده‌اند**.

## انجام شده
- گام ۰ و ۱ (کامیت `8c8132d`): پروفایل `hardcore`، `--profile=`، `tests/test_hardcore.gd`.
- گام ۲ (کامیت `1aaf07b`): `Economy.unlock_stalled` (وام قفل‌شکن از خزانه)، `tools/probe_economy.gd`، `tests/test_lock_loan.gd`، صادرات `export_goods_price` 3.6 به 4.5 و `export_produce_price` 1.4 به 1.8. **اندازه‌گیری نشده.**
- گام ۳ (کامیت `0442c52`): `EventLog.load_existing` و بازسازی در `open(path, true)`، `tests/test_log_resume.gd`.

- گام ۴الف: `src/ui/fa.gd` (جدول مرکزی: نام شهروندان، ساختمان‌ها، مشاغل، فعالیت‌ها، جمله‌های فید، ارقام فارسی)، `hud.gd` کامل به آن وصل شد (فید، پنل شهر، اینسپکتور، نمودار، بنر، دکمه‌ها)، `language = "fa"` روی Labelها، `tests/test_fa.gd`. اجرا نشده.
- گام ۴ب۱: toastهای `main.gd` و نام فارسی روی سر شهروند.
- گام ۴ج (پچ `step4c`): `Report.build` و `Director.day_md` فارسی، `arc_text` فارسی و `arc_text_raw` انگلیسی برای ابزارها، `Fa.ARC_STEPS`، `highlights.md` فارسی، دو چک تازه در `test_fa.gd`. لاگ‌های کنسول عمداً انگلیسی ماندند.
- گام ۵ (پچ `step5`): `record.cmd` (راهنمای سرعت، پروفایل در نام خروجی)، `docs/RECORDING.md`، نوشتن `highlights.md` هنگام خروج، بخش Names در README (CIVITAS = نام محصول، Autonomous City = نام فنی، RootVoid = برند سازنده). `config/name` عمداً عوض نشد (پوشهٔ `user://`).
- گام ۶: `HANDOFF.md` و `KNOWN_ISSUES.md` با کد تطبیق داده شدند (۱۰ فعالیت `later`، پلیس وجود دارد، سن زیاد می‌شود، آیکون HUD هست، بندهای کهنهٔ highlights/۹:۱۶).

## اولین کار روی ماشین با Godot
```
godot --headless --path . --import
godot --headless --path . -s res://tests/run_all.gd
godot --headless --path . -s res://tests/test_fa.gd
godot --headless --path . -s res://tools/probe_economy.gd -- --days=30 --seeds=1,7,42,1337 --profiles=balanced,hardcore
```
خروجی probe (inj/day، drain/day، unpaid، evict، unemp، lock_days) را در `docs/KNOWN_ISSUES.md` زیر «گام ۲ اقتصاد» بنویس. برای «قبل»: `git stash` یا checkout کامیت `8c8132d` و همان probe را اجرا کن (فایل probe را کپی کن). اگر `balanced` هنوز در ۳۰ روز فرو می‌پاشد، اول `unpaid` و `lock_days` را ببین؛ بعد `rent_per_day` و `tax_rate` و `city_upkeep` در `data/config.json`.

## نکته‌های فنی
- ۲۲ فایل در `git status` فقط تفاوت پایان خط (CRLF) دارند؛ `git diff --ignore-cr-at-eol` خالی است. کامیتشان نکن.
- در ریپو همهٔ فایل‌ها LF ذخیره‌اند؛ روی ویندوز checkout با CRLF می‌شوند. پایان خط را در کامیت عوض نکن (`git diff --stat` باید فقط خط‌های واقعاً تغییرکرده را نشان بدهد).

## مانده (همه نیازمند Godot)
- اجرای بالا؛ رفع خطاها؛ هر «Latin text» و هر کلید `Fa.missing` به `fa.gd` اضافه شود.
- راست‌به‌چپ و تراز Labelها و پنل گزارش با چشم دیده شود.
- ثبت نتیجهٔ probe اقتصاد در KNOWN_ISSUES («قبل» با کامیت `8c8132d`).
- یک ضبط واقعی 1080p تا عدد حجم در `RECORDING.md` جایگزین برون‌یابی شود.
- پرفرمنس (۱۴٫۸fps در Quality Low) و تعادل طلاق/تولد؛ جزئیات در `docs/HANDOFF.md` بند ۴.
