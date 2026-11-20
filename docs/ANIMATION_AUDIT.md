# ممیزی انیمیشن (فاز ۱ پرامپت v7) — فقط خواندن، هیچ کد تغییر نکرد

هدف: بدانیم از ۶۹ فعالیت کاتالوگ، کدام‌ها برای بیننده **قابل تشخیص** هستند و کدام‌ها به یک ژست
عمومی فرو می‌ریزند. عددها از خودِ کد و `data/activities.json` آمده‌اند، نه از حدس.

## ۱. زنجیرهٔ ژست چطور کار می‌کند (واقعیت کد)

| گام | فایل:خط | چه می‌کند |
|---|---|---|
| کاتالوگ | `data/activities.json` | هر فعالیت یک `pose` دارد (۱۴ مقدار متمایز روی ۶۹ فعالیت) + `prop` + `fx` + `sfx` |
| انتخاب ژست | `city_actors.gd:574` `_pose_of(c)` | آن ۱۴ را به **۱۰ ژست رندرشده** فرو می‌کاهد: `walk, eat, work, talk, sit, fight, exercise, fall, sleep, idle` |
| اجرا | `city_actors.gd:605` `_pose(rig, c, pose, dt)` | **پروسیجرال**: فقط چرخش بازو/پا/تنه با `_ease_x` (لرپ نمایی). نه Tween، نه AnimationPlayer، نه فایل انیمیشن |
| اعضای ریگ | `city_actors.gd:22` `class Rig` | `leg_l, leg_r, arm_l, arm_r, torso, head, hand` — `hand` لنگر prop است |
| prop | `_prop_kind_of` (`:1135`) + `_prop_for` (`:1075`) | ۵۲ فعالیت `prop` اعلام می‌کنند و هر ۵۲ پیاده‌سازی دارند؛ یک شکل مکعبی مشترک برای `hammer/tool/baton/broom/match/spray/cuffs` |
| افکت | `_fx_burst` با فیلد `fx` فعالیت | ۱۲ نوع افکت (heart، coins، steam، smoke، spark، sweat، anger، star، dust، chat، zzz) |

نگاشت دقیق `pose` کاتالوگ ← ژست رندرشده:
`sit, study, drive → sit` · `cook, work, shop → work` · `talk, pray → talk` · بقیه یک‌به‌یک.

**نتیجهٔ عملی برای فاز ۲:** اضافه‌کردن ژست تازه = یک شاخهٔ `match` در `_pose` با چند عدد چرخش،
و برای prop یک `match` در `_prop_for`. هیچ موتور انیمیشن تازه‌ای لازم نیست.

## ۲. سه یافتهٔ مهم

1. **۱۰ فعالیت `later` هستند و ژستشان هرگز اجرا نمی‌شود** (`activities.gd:146`): `marry`، `divorce`،
   `arrest`، `trial`، `baby_care`، `play_with_child`، `drive_car`، `bus_ride`، `taxi`، `park_car`.
   از فهرست A پرامپت، **`marry` و `arrest` و `trial`** در همین دسته‌اند: این لحظه‌ها از رویداد
   `Society` می‌آیند، نه از فعالیت. پس ژست‌دادن به آن‌ها یعنی وصل‌کردن view به همان رویدادها —
   نه عوض‌کردن `pose` در کاتالوگ (که بی‌اثر است).
2. **`kiss`، `steal`، `pickpocket`، `scam`، `bribe`، `arson`، `argue` هم اکنون با ژست‌های عمومی
   اجرا می‌شوند** (`talk`/`walk`/`fight`) و فقط prop و افکتشان متفاوت است؛ از فاصلهٔ دوربین
   پیش‌فرض، «دزدی» و «گفت‌وگو» یکی دیده می‌شوند.
3. **صحنهٔ دونفره وجود ندارد:** view هر شهروند را جدا می‌چیند (`_assign_stations`)، پس «قرار» و
   «دعوا» دو نفر را روبه‌روی هم قرار نمی‌دهد. منطق زوجی سمت sim هم نیست
   (`PAIRED_ACTIVITIES`/`_try_start_pair` در `src` وجود ندارند — `tests/pending/`).

## ۳. جدول ۶۹ فعالیت

«تشخیص‌پذیری» = آیا بیننده از فاصلهٔ دوربین پیش‌فرض، این فعالیت را از ژست‌های دیگر جدا می‌بیند؟
«اهمیت» = A باید جدا و خوانا باشد (فهرست پرامپت v7)، B صحنهٔ مکمل، C پرکننده.

| id | نام فارسی | pose فعلی | ژست رندرشده | تشخیص‌پذیری | اهمیت | پیشنهاد |
|---|---|---|---|---|---|---|
| `sleep_home` | خواب در خانه | sleep | sleep | بله | C | بدون تغییر |
| `shower` | دوش گرفتن | idle | idle | خیر | C | پرده/قطرهٔ آب؛ فعلاً رها |
| `eat_home` | خوردن در خانه | eat | eat | بله | B | بشقاب روی میز، نه در دست |
| `cook_home` | آشپزی خانگی | cook | work | ضعیف | B | ژست آشپزی: تکان دست روی ماهیتابه |
| `grocery` | خرید خواروبار | shop | work | ضعیف | C | کیف در دست کافی است |
| `toilet` | دستشویی | idle | idle | خیر | C | رها شود |
| `tidy_home` | مرتب‌کردن خانه | cook | work | ضعیف | C | جارو در دست کافی است |
| `nap` | چرت کوتاه | sleep | sleep | بله | C | بدون تغییر |
| `desk_office` | کار پشت میز | work | work | ضعیف | C | لپ‌تاپ روی میز |
| `shop_sell` | فروش در مغازه | work | work | ضعیف | C | پول روی پیشخوان |
| `cook_restaurant` | آشپزی حرفه‌ای | cook | work | ضعیف | B | مثل cook_home |
| `barista` | قهوه‌ساز | work | work | ضعیف | C | فنجان روی پیشخوان |
| `nurse` | پرستاری | work | work | ضعیف | C | بالای تخت بیمار |
| `doctor` | ویزیت بیمار | work | work | ضعیف | C | معاینه: خم شدن روی بیمار |
| `teach` | درس دادن | talk | talk | ضعیف | B | اشاره به تخته، رو به جمع |
| `police_patrol` | گشت پلیس | walk | walk | بله | B | باتوم + قدم زدن؛ خوب است |
| `firefighter` | آتش‌نشانی | work | work | ضعیف | C | شیلنگ + خم شدن |
| `drive_bus` | رانندگی اتوبوس | drive | sit | ضعیف | C | فرمان + نشستن |
| `construction` | ساختمان‌سازی | work | work | ضعیف | C | چکش + حرکت ضربه |
| `factory_line` | خط کارخانه | work | work | ضعیف | C | ابزار روی میز کار |
| `manage` | مدیریت | work | work | ضعیف | C | لپ‌تاپ |
| `bank_clerk` | کارمند بانک | work | work | ضعیف | C | پول روی پیشخوان |
| `read_book` | کتاب خواندن | study | sit | ضعیف | C | کتاب در دست کافی است |
| `school_class` | کلاس درس | study | sit | ضعیف | B | چند صندلی + معلم ایستاده |
| `university` | دانشگاه | study | sit | ضعیف | C | مثل school_class |
| `library_study` | مطالعه در کتابخانه | study | sit | ضعیف | C | کتاب + میز |
| `skill_course` | دورهٔ مهارت | study | sit | ضعیف | C | ابزار در دست |
| `cafe_sit` | نشستن در کافه | sit | sit | ضعیف | A | نشستن روبه‌روی میز، فنجان روی میز، دو نفر جفت |
| `restaurant_meal` | غذای رستوران | eat | eat | ضعیف | A | میز + بشقاب روی میز + حرکت خوردن |
| `gym_workout` | تمرین در باشگاه | exercise | exercise | بله | B | دمبل + حرکت؛ خوب است |
| `park_walk` | پیاده‌روی در پارک | walk | walk | بله | C | بدون تغییر |
| `park_run` | دویدن | exercise | exercise | بله | C | بدون تغییر |
| `picnic` | پیک‌نیک | sit | sit | ضعیف | B | سبد روی زمین، نشستن حلقه‌ای |
| `cinema` | سینما | sit | sit | ضعیف | B | ردیف صندلی + رو به جلو |
| `bar_night` | بار شبانه | sit | sit | ضعیف | B | لیوان روی میز بلند |
| `club_dance` | رقص در کلوب | exercise | exercise | ضعیف | B | رقص: تکان ریتمیک بدن و بازو |
| `concert` | کنسرت | sit | sit | ضعیف | C | تماشاچی روبه‌جلو |
| `boardgame` | بازی گروهی | sit | sit | ضعیف | B | میز + کارت روی میز، دو نفر روبه‌رو |
| `read_park` | کتاب در پارک | study | sit | ضعیف | C | کتاب + نشستن روی نیمکت |
| `chat` | گپ دوستانه | talk | talk | ضعیف | B | چرخش سر به سمت مخاطب |
| `date` | قرار عاشقانه | sit | sit | ضعیف | A | قرار: دو نفر روبه‌رو، گل در دست، بدن متمایل به جلو |
| `gift` | هدیه دادن | talk | talk | ضعیف | A | offer: هر دو دست جلو، هدیه در دست |
| `confess_love` | اعتراف عشق | talk | talk | ضعیف | A | lean_offer یا kneel + قلب |
| `kiss` | بوسه | talk | talk | خیر | A | ژست بوسه: بدن‌ها نزدیک، سرها متمایل، دست روی شانه |
| `marry` | ازدواج | talk | talk **(later)** | خیر | A | فعالیتش later است و اجرا نمی‌شود؛ ژست باید از رویداد Society بیاید |
| `invite_home` | دعوت به خانه | sit | sit | ضعیف | B | فنجان + نشستن جفت |
| `divorce` | طلاق | talk | talk **(later)** | خیر | B | later است؛ از رویداد: فاصله گرفتن، کاغذ |
| `argue` | دعوای لفظی | fight | fight | ضعیف | A | point_argue: انگشت اشاره + تکان تند، بدون ضربه |
| `fight` | درگیری فیزیکی | fight | fight | بله | A | موجود کافی است |
| `steal` | دزدی | walk | walk | خیر | A | sneak_grab: خم شدن، برداشتن، نگاه اطراف |
| `pickpocket` | کیف‌قاپی | walk | walk | خیر | A | sneak_grab نزدیک قربانی، بدون تماس گرافیک |
| `scam` | کلاهبرداری | talk | talk | خیر | A | offer_paper: کاغذ جلو، دست‌دادن دوستانهٔ دروغین |
| `vandalize` | خرابکاری | fight | fight | ضعیف | C | اسپری + حرکت افقی |
| `arson` | آتش‌زدن | walk | walk | خیر | A | crouch_light: خم شدن، روشن کردن، عقب کشیدن |
| `murder` | قتل (غیرگرافیک) | fight | fight | ضعیف | A | حملهٔ کوتاه + stagger_fall قربانی (fall موجود است) |
| `arrest` | بازداشت | walk | walk **(later)** | خیر | A | later است؛ escort: دست‌ها پشت، پلیس کنار |
| `trial` | دادگاه | talk | talk **(later)** | خیر | A | later است؛ ایستادن در جایگاه + قاضی نشسته |
| `bribe` | رشوه | talk | talk | خیر | A | offer_money: پول مخفیانه جلو، نگاه به اطراف |
| `hospital_visit` | مراجعه به بیمارستان | sit | sit | ضعیف | A | روی تخت/معاینه نشسته با پزشک ایستاده |
| `take_medicine` | دارو خوردن | eat | eat | ضعیف | C | قرص در دست کافی است |
| `recover` | استراحت درمانی | sleep | sleep | بله | C | بدون تغییر |
| `funeral` | تشییع | pray | talk | ضعیف | A | kneel_cry: زانو زدن، گل گذاشتن، جمع ایستاده |
| `family_dinner` | شام خانوادگی | eat | eat | ضعیف | B | میز + بشقاب، چند نفر نشسته |
| `baby_care` | مراقبت از بچه | talk | talk **(later)** | خیر | C | later است؛ بغل کردن |
| `play_with_child` | بازی با بچه | exercise | exercise **(later)** | خیر | B | later است؛ پرتاب/گرفتن توپ |
| `drive_car` | رانندگی | drive | sit **(later)** | خیر | C | later است؛ نشستن + فرمان |
| `bus_ride` | سوار اتوبوس | sit | sit **(later)** | خیر | C | later است؛ ردیف نشستن |
| `taxi` | تاکسی | sit | sit **(later)** | خیر | C | later است |
| `park_car` | پارک کردن | drive | sit **(later)** | خیر | C | later است |

**جمع‌بندی:** 9 فعالیت قابل تشخیص، 42 ضعیف، 18 نامرئی. از 19 مورد گروه A،
تنها `fight` (و تا حدی `police_patrol`/`gym_workout` در گروه B) الان خوانا است.

## ۴. اولویت فاز ۲ (ژست‌های تازه)

به ترتیب اثر روی ویدیو:

| ژست تازه | برای | کار |
|---|---|---|
| `sneak_grab` | `steal`, `pickpocket` | خم شدن + دست جلو + سر چرخیده |
| `offer` | `gift`, `bribe`, `scam` | دو دست جلو، بدن کمی عقب |
| `lean_love` | `date`, `confess_love`, `kiss` | بدن‌ها متمایل به هم، سر نزدیک |
| `point_argue` | `argue` | بازوی صاف به جلو + تکان تنه، بدون ضربه |
| `crouch_light` | `arson` | خم شدن + دست پایین + عقب کشیدن |
| `kneel_cry` | `funeral` | زانو + سر پایین + گل گذاشتن |
| `escort` | `arrest` (از رویداد) | دست‌ها پشت + پلیس کنار |
| `stagger_fall` | قربانی `fight`/`murder` | `fall` موجود است؛ فقط پیوند به رویداد لازم است |
| `carry_box_exit` | `lost_job`/`quit_job` (رویداد) | جعبه در بغل + حرکت به سمت در |

## ۵. اجرا نشده در این فاز

- هیچ کدی تغییر نکرد (فاز ۱ فقط خواندن است)، پس هیچ تستی هم لازم نبود؛ `git status` باید تمیز بماند
  جز همین فایل.
- ژست‌های تازه پیاده نشده‌اند (فاز ۲)، prop و صحنهٔ دونفره هم دست نخورده (فاز ۳).
- دیدن با چشم در Godot انجام نشده؛ همهٔ judgments خواندنی‌اند.
