# طرح «تعامل هدف‌دار» — فاز ۱ (CIVITAS)

seed مرجع **۷** · مبنای اعداد: `out/audit_all_7.txt` (+ `tools/probe_roles.gd`) · ۲۶ نوامبر
هدف طرح: هر فعالیتی که لاگ می‌شود، روی پرده هم واقعاً همان اتفاق باشد — قربانی/شریک واقعی، مکان واقعی — نه ترفند ویو.

## ۰. واقعیت‌های اندازه‌گیری‌شده‌ای که طرح رویشان سوار است
- نقش‌های واقعی **هستند** (`probe_roles.gd`، seed 7): police ۲ (Mitra#3، Nora#34)، judge ۱ (Kian#16)، guard ۱ (Kamran#17).
  ساختمان‌ها: police#31 door(19,11) · court#19 door(27,30) · prison#18 door(41,20) · townhall#22 door(51,5).
- ۱۷ روز: pickpocket ۹ (۸ مورد کسی ≤۶م)، steal ۸ (**۵ بی‌قربانی**، همه داخل)، fight ۱.
  دستگیری در کل ران **۱ بار** (d16 Jonas) و آن‌جا پلیس ۱۱م بود؛ میانگین فاصلهٔ پلیس در جرایم **۷۸۳ متر**.
- date ۲۸ ورود → ۱۶ هم‌مکان · kiss ۲ ورود → ۰ · shotlist: **۰ READY** از تمام DATE/KISS، ۲۱ مورد `partner doing -`.
- هیچ نوع ساختمانی غایب نیست ⇒ ALIAS در این seed بی‌اثر است (alias=0 برای همهٔ ۲۴ فعالیت).

## ۱. قاعدهٔ مرکزی
هر فعالیتی که طرف مقابل دارد، هدف را **در لحظهٔ انتخاب** می‌گیرد و در `act.target` می‌برد؛ اثر هم روی **همان id** می‌نشیند.
شمردنِ «کسی که اتفاقی نزدیک بود» در لحظهٔ پایان حذف می‌شود (به‌جز پشتیبان سازگاری).

### ۱.۱ انتخاب هدف — `Activities.top_candidates` (اکنون ۲۶۱-۲۶۸ فقط LOVE)
- برای `cls == "crime"` هم هدف ست شود: تابع تازهٔ `_pick_victim(w, c, bid)` = نزدیک‌ترین شهروند زندهٔ غیرخودی که داخل ساختمان نیست و ≤ `CONTACT_R` (۶م) از **درب محل وقوع** است (bid<0 → از خودِ عامل).
- برای فعالیت‌های دو‌نفرهٔ دیگر (chat / argue / family_dinner / hospital_visit / boardgame) همان تابع شریک را می‌دهد.
- انتخاب **قطعی** (کم‌ترین id) تا `world.rng` مصرف نشود: تغییر اعداد فقط باید از تغییر کد بیاید، نه از انتخاب هدف.
- اگر هدفی پیدا نشد، جرم از کاندیدها بیرون می‌ماند (هم‌شکل LOVE در `eligible` خط ۱۶۰) — دیگر جرم بی‌قربانی لاگ نمی‌شود.

### ۱.۲ فاز نزدیک‌شدن — `Actions.move_step`
- الگو همان `help_friend` (خط ۱۷۹-۱۸۸) است: برای act نوع `activity` با `target` معتبر، هر ۶ تیک مبدأ به کاشی هدف به‌روز می‌شود و `_arrive` وقتی فاصله ≤ **۱.۵م** به **هدف** برسد (نه به درِ ساختمان).
- اگر هدف ناپدید/داخل شد: یک‌بار هدف‌گذاری مجدد از افراد ≤۶م؛ وگرنه `_fail(c, w, "no_target")`.
  یعنی: بدون قربانی هیچ رویدادی ثبت نمی‌شود؛ نمایش، دیگر لازم نیست چیزی را جبران کند.

### ۱.۳ اثر روی همان هدف — `Activities.complete` (خط ۳۱۴ و ۳۸۹)
`var victim := w.citizens.get(int(c.act.get("target", -1)))` و اگر معتبر و در دسترس نبود، همان `_nearby_partner` فعلی به‌عنوان آخرین پشتیبان.

### ۱.۴ قرار/بوسه/اعتراف: تعهد شریک + فاز انتظار
- `eligible` خط ۱۶۰: شریک باید **آزاد** باشد (`mate.act` خالی یا `phase == "travel"`) ⇒ ۲۱ مورد `partner doing -` ریشه‌کن می‌شود.
- `Actions._send_partner` (خط ۴۷) بماند و روی act شریک `"committed": true` بگذارد؛ در `Agent._decide` شهروند committed تا رسیدن دوباره تصمیم نگیرد.
- فاز تازه `"wait"`: `_arrive`ِ مبتکر اگر شریک نرسیده ⇒ `phase = "wait"` تا `WAIT_TICKS` (۳۰ تیک ≈ ۳۰ دقیقهٔ شهر)؛ با رسیدن شریک هر دو `"do"`؛ پایان مهلت ⇒ `_fail` بدون رویداد.
  قاعده: **یا دو نفر روی پرده، یا قرار اصلاً برگزار نشود.**

### ۱.۵ عدالت: پلیس/قاضی/زندان واقعی
- `Society.register_crime` (خط ۲۵): تاس فقط برای «گزارش شد/نشد» می‌ماند. اگر گزارش شد ⇒ نزدیک‌ترین پلیسِ آزاد (`occupation=="police"`, زنده, در زندان نباشد) مأموریت می‌گیرد:
  `Actions.begin(officer, w, {"type": "pursue", "target": culprit.id, "crime": crime_id, "victim": victim_id})`.
  `state` مجرم تا رسیدن پلیس دست‌نخورده می‌ماند؛ `arrested` وقتی لاگ می‌شود که پلیس ≤۱.۵م برسد. (امروز: خط ۳۶-۴۷ دایسِ دور، پلیس هیچ‌وقت نزدیک نمی‌شود.)
- نوع تازه `"pursue"` در `actions.gd` — کوچک‌ترین تغییر، **بدون ردیف تازه در `data/`**:
  `_destination` = کاشی هدف · `move_step` مانند `help_friend` · `_arrive` فوری · `duration ~۴` تیک · `_finish` = `Society.commit_arrest(w, culprit, crime, victim_id)` · افزودن `"pursue"` به `NON_INTERRUPTIBLE_DO`.
  چرا نه یک ردیف JSON: `Activities.for_job` (خط ۶۲) هر def با `job=true` را به هر ساختمانِ هم‌تگ می‌دهد ⇒ ریسک نشتِ مأموریت پلیس به کاتالوگ عادی شهروندان.
- محاکمه (`world._process_justice_cases`): در روز محاکمه، قاضی واقعی (`occupation=="judge"`) به دادگاه فرستاده شود و `trial_verdict` وقتی لاگ شود که او داخل دادگاه باشد (امروز `trial()` خط ۵۴ فقط یک اسم در لاگ می‌نویسد).
- زندان: `commit_sentence` (خط ۹۵) `c.pos` را از `prison.door` به یک **جای داخلی** (`w.random_spot(prison)`) ببرد؛ `jail_step` (خط ۱۱۶) همان‌جا نگه دارد و آزادی از در باشد.

### ۱.۶ فاز ۳ — ویو (جدا، بعد از تأیید سیم)
`city_actors.gd:1313` (حدس قربانی با `Activities._nearby_partner`)، ۱۳۲۶-۱۳۴۵ (نقطهٔ وسط + تله‌پورت)، `_pickpocket_stage_*` (خط ۵۷-۵۹) و واکنش قربانی — همه فقط از `act.target` بخوانند.
قاعده: ویو **هرگز** `Activities._nearby_partner` را صدا نزند و هیچ شهروندی را جابه‌جا نکند.

## ۲. نقشهٔ فایل‌ها
| فایل | تغییر | حجم تخمینی |
|---|---|---|
| `src/sim/activities.gd` | `top_candidates` (هدف جرم/اجتماعی)، `eligible` (شریک آزاد، جرم بی‌هدف حذف)، `complete` (خواندن `act.target`)، تابع تازهٔ `_pick_victim` | ~۵۰ خط |
| `src/sim/actions.gd` | نوع `pursue`، فاز `wait`، بازهدف‌گذاری در `move_step`، گیت `_arrive`، `NON_INTERRUPTIBLE_DO` | ~۷۰ خط |
| `src/sim/society.gd` | `register_crime` (dispatch)، `commit_arrest` تازه، `trial` (حضور قاضی)، `commit_sentence` + `jail_step` (جای داخلی زندان) | ~۴۵ خط |
| `src/sim/world.gd` | فقط اگر ارسال قاضی در `_process_justice_cases` لازم شود | ~۱۰ خط |
| `src/sim/decision.gd` | فقط اگر گزینهٔ جرمِ بی‌هدف باید حذف شود (خط ۱۸۲ از قبل target-aware است) | ۰-۵ خط |
| `src/view/city_actors.gd` | فاز ۳: حذف تله‌پورت و حدس، خواندن `act.target` | ~۴۰ خط **حذف** |
| `tests/*` | ۴ سوئیت + اعداد (بند ۳) | — |
| `data/` | **صفر تغییر** (تغییر تنطیمات ⇒ اسکن دوباره) | — |

## ۳. تست‌هایی که می‌شکنند (با گریپ روی درخت، نه حدس)
1. **قطعی:** `tests/test_justice.gd:34-35` — انتظار دارد `register_crime` در همان تیک `state=="arrested"` کند. با dispatch می‌شکند.
   اصلاح: چکِ «`crime_reported` + یک مأموریت pursue فعال»، بعد پلیس را کنار مجرم بگذار و تیک بزن تا `arrested` بیاید.
2. `tests/run_tests.gd:152-156` — هوک صریح `Society.arrest(...,1.0)` می‌ماند ⇒ احتمالاً سبز؛ باید دوباره اجرا شود. اگر `commit_sentence` جای داخلی زندان را عوض کند، بازهم `state=="jailed"` برقرار است.
3. `tests/test_critique.gd:32-35` — سبز اگر امضای `Actions.begin` عوض نشود (گیت `wait`/`pursue` فقط روی aid/type کلید می‌خورد، نه روی work).
4. `tests/test_director.gd` و `tests/test_camera_director.gd` — شمارش‌ها (`74 taken + 3 queued of 77`) و آستانهٔ صف جابه‌جا می‌شوند؛ عدد تازه از یک ران خوانده شود، نه از کامنت.
5. `tests/test_story_acts.gd` + پنجرهٔ پرده‌ها — verdict از لاگ می‌آید ⇒ اسکن دوبارهٔ seed.
6. `tests/test_hardcore.gd` — اعداد سرتاسری.
7. `tests/test_lock_loan.gd` و `tools/lock_check.gd` — `story18 tick=7560 money=7973.5587924495 entries=148 alive=40` **باطل** می‌شود؛ بعد از تثبیت config دوباره مبنا بگیر و تغییر را «رگرسیون» نخوان.
8. `tests/test_poses.gd:51` — `pickpocket_react` باید در کاتالوگ ویو بماند (فاز ۳ فقط حدس را برمی‌دارد).

## ۴. معیار پذیرش (همان بند ۴ بریف)
1. `tools/probe_shotlist.gd -- --seed=<s> --days=17` ⇒ **≥۹۰٪ READY** برای جرم و قرار (امروز: جرم ۸/۹، قرار ۰/۳۱).
2. اسکن seed برای `story_acts` (هر seed ~۳ دقیقه).
3. بعد ضبط: `tools/record_segments.sh 720` (~۲۰ دقیقه) + بازبینی کات‌لیست‌ها.

## ۵. هزینهٔ صریح
هر تغییر در `src/sim` ⇒ seed فعلی، `out/seed_*.jsonl`، `out/mp4/*` و همهٔ ضبط‌ها منسوخ؛ در عوض قفل (lock) دوباره مبنا می‌شود.
`probe_audit_all` ۱۷ روز ≈ ۵:۲۳ · `probe_shotlist` ۱۷ روز ≈ ۵:۲۳ · اسکن هر seed ≈ ۳ دقیقه · `run_all` یک‌بار در پایان ≈ ۴۰ دقیقه.
