# پرامپت تحویل (نسخهٔ ۵، بعد از گام ۶ (همهٔ گام‌های برنامه نوشته شده‌اند)) - CIVITAS / Autonomous City (Godot 4.4, GDScript)

تو ادامه‌دهندهٔ یک پروژهٔ نیمه‌تمام هستی. اول بخوان: `README.md`، `docs/STATUS.md`، `docs/HANDOFF.md`، `docs/KNOWN_ISSUES.md`. به کد اعتماد کن، نه به سندِ کهنه. هدف پروژه در `HANDOFF_PROMPT.md` است (شهر ۴۰ نفره، خروجی نهایی ویدیوی یوتیوب فارسی؛ صداقت شبیه‌ساز و فارسی بودن هر چیزی که بیننده می‌بیند مهم‌ترین است).

## قواعد کار
- `src/sim` فقط `RefCounted`؛ هر تصادفی فقط از `world.rng`. عدد قابل‌تنظیم در `data/config.json`.
- تورفتگی با تب. نوع صریح بنویس؛ `:=` فقط وقتی سمت راست Variant نیست (Dictionary، `get()`، آرایهٔ untyped، تابع بدون نوع برگشتی ممنوع).
- پایان خط را عوض نکن (LF). ۲۲ فایل در `git status` فقط نویز CRLF هستند؛ کامیتشان نکن (فقط با `git add` مسیر مشخص).
- فونت UI فقط Vazirmatn، بدون گلیف نمادی (◈ ▸ → ★ ≥).
- کلیدهای داخلی، فرمت JSONL و منطق sim انگلیسی بمانند؛ فقط لایهٔ نمایش از طریق `src/ui/fa.gd` فارسی شود.
- کار در فازهای کوچک؛ بعد از هر فاز فقط فایل‌های تغییرکرده + پچ + خلاصهٔ کوتاه. هر ادعای «درست شد» باید عدد/تست داشته باشد. Godot اگر نصب نیست، لیست «اجرا نشده» بده.

## انجام شده (همه بدون اجرا، چون Godot نصب نبود)
- گام ۰ و ۱ (`8c8132d`): پروفایل `hardcore`، `--profile=`، `tests/test_hardcore.gd`.
- گام ۲ (`1aaf07b`): `Economy.unlock_stalled` (وام قفل‌شکن)، `tools/probe_economy.gd`، `tests/test_lock_loan.gd`، قیمت صادرات 4.5/1.8. **اندازه‌گیری نشده.**
- گام ۳ (`0442c52`): `EventLog.load_existing` و بازسازی هنگام resume، `tests/test_log_resume.gd`.
- گام ۴الف (`a93a9db`): `src/ui/fa.gd`، `hud.gd` کامل وصل شد، `tests/test_fa.gd`.
- گام ۴ب۱: toastهای `main.gd` و نام فارسی روی سر شهروند.
- **گام ۴ج (کامیت نشده؛ پچ `step4c.patch`)**: `Report.build` کاملاً فارسی (خروجی `Fa.digits`)؛ `Director.day_md` فارسی؛ `Director.arc_text` فارسی و `arc_text_raw` انگلیسی (برای `story_arcs` و ابزارها)؛ `Fa.ARC_STEPS` و `Fa.arc_step`؛ جدول `out/highlights.md` در `main.gd` فارسی؛ `run_tests.gd` و `test_report_on_exit.gd` هماهنگ شدند؛ دو چک تازه در `test_fa.gd` (گزارش و خط زمانی بدون حرف لاتین). **لاگ‌های کنسول عمداً انگلیسی ماندند** (برای بیننده نیستند، کنسول ویندوز فارسی را خراب نشان می‌دهد).

- **گام ۵ (کامیت نشده؛ پچ `step5.patch`، روی گام ۴ج)**: `record.cmd` (راهنمای سرعت، هشدار حجم، پروفایل در نام فایل خروجی `..._<profile>.avi`)؛ `docs/RECORDING.md` بازنویسی شد (جدول طول فیلم برای هر سرعت، تبدیل AVI به MP4 با ffmpeg، هشدار حجم: ≈۲۰۰MB/دقیقه در 720p30 اندازه‌گیری‌شده، 1080p برون‌یابی)؛ `main.gd`: `_write_highlights()` جدا شد و هنگام خروج هم `out/highlights.md` نوشته می‌شود (در ضبط کسی T نمی‌زند)؛ README: بخش «Names» (CIVITAS = نام محصول و `config/name`، Autonomous City = نام فنی، RootVoid = برند سازنده) و مسیرهای `user://` درست شد؛ `run_tests.gd` عنوان CIVITAS. `config/name` عمداً عوض نشد (پوشهٔ `user://` را تعیین می‌کند).

- **گام ۶ (کامیت نشده؛ پچ `step6.patch`)**: `docs/HANDOFF.md`، `KNOWN_ISSUES.md`، `STATUS.md` با کد تطبیق داده شدند (۱۰ فعالیت `later`، پلیس وجود دارد، سن زیاد می‌شود، آیکون HUD هست، بندهای کهنهٔ highlights و ۹:۱۶ علامت‌گذاری شدند).

## مانده (همه نیازمند Godot)
هیچ گامی از برنامهٔ ۰ تا ۶ نوشته‌نشده نمانده؛ کل کار **اجرا و راستی‌آزمایی** است. ترتیب در `docs/HANDOFF.md` بند ۴. پیش از هر چیز سه پچ `step4c`، `step5`، `step6` را (اگر ریفلیس نشده‌اند) اعمال و فقط با `git add` مسیر مشخص کامیت کن.

## اولین کار روی ماشین با Godot
```
godot --headless --path . --import
godot --headless --path . -s res://tests/run_all.gd
godot --headless --path . -s res://tests/test_fa.gd
godot --headless --path . -s res://tools/probe_economy.gd -- --days=30 --seeds=1,7,42,1337 --profiles=balanced,hardcore
```
- خروجی probe را در `docs/KNOWN_ISSUES.md` زیر «گام ۲ اقتصاد» بنویس؛ «قبل» را با checkout کامیت `8c8132d` بگیر. اگر `balanced` هنوز در ۳۰ روز فرو می‌پاشد: اول `unpaid` و `lock_days`، بعد `rent_per_day`، `tax_rate`، `city_upkeep`.
- هر خطی که `test_fa` با «Latin text in report/story» چاپ کرد و هر کلید `Fa.missing` را اصلاح/اضافه کن.
- جهت راست‌به‌چپ و تراز Labelها (پنل گزارش هم) را در خود Godot ببین (تأییدنشده).
