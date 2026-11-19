# وضعیت تحویل (به‌روز بعد از گام ۳)

پرامپت اصلی: `HANDOFF_PROMPT.md` (کنار این پروژه). Godot در نشست‌های قبلی نصب نبود، پس **هیچ‌کدام از تغییرهای گام ۲ و ۳ اجرا نشده‌اند**.

## انجام شده
- گام ۰ و ۱ (کامیت `8c8132d`): پروفایل `hardcore`، `--profile=`، `tests/test_hardcore.gd`.
- گام ۲ (کامیت `1aaf07b`): `Economy.unlock_stalled` (وام قفل‌شکن از خزانه)، `tools/probe_economy.gd`، `tests/test_lock_loan.gd`، صادرات `export_goods_price` 3.6 به 4.5 و `export_produce_price` 1.4 به 1.8. **اندازه‌گیری نشده.**
- گام ۳ (کامیت `0442c52`): `EventLog.load_existing` و بازسازی در `open(path, true)`، `tests/test_log_resume.gd`.

## اولین کار روی ماشین با Godot
```
godot --headless --path . --import
godot --headless --path . -s res://tests/run_all.gd
godot --headless --path . -s res://tools/probe_economy.gd -- --days=30 --seeds=1,7,42,1337 --profiles=balanced,hardcore
```
خروجی probe (inj/day، drain/day، unpaid، evict، unemp، lock_days) را در `docs/KNOWN_ISSUES.md` زیر «گام ۲ اقتصاد» بنویس. برای «قبل»: `git stash` یا checkout کامیت `8c8132d` و همان probe را اجرا کن (فایل probe را کپی کن). اگر `balanced` هنوز در ۳۰ روز فرو می‌پاشد، اول `unpaid` و `lock_days` را ببین؛ بعد `rent_per_day` و `tax_rate` و `city_upkeep` در `data/config.json`.

## نکته‌های فنی
- ۲۲ فایل در `git status` فقط تفاوت پایان خط (CRLF) دارند؛ `git diff --ignore-cr-at-eol` خالی است. کامیتشان نکن.
- در ریپو همهٔ فایل‌ها LF ذخیره‌اند؛ روی ویندوز checkout با CRLF می‌شوند. پایان خط را در کامیت عوض نکن (`git diff --stat` باید فقط خط‌های واقعاً تغییرکرده را نشان بدهد).

## مانده
- گام ۴: فارسی‌سازی لایهٔ نمایش (`src/ui/fa.gd`).
- گام ۵: `docs/RECORDING.md` (ffmpeg، حجم، سرعت)، یکدست‌سازی نام پروژه.
- گام ۶: به‌روزرسانی `docs/HANDOFF.md` و گزارش نهایی.
