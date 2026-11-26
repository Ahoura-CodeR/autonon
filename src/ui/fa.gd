class_name Fa
extends RefCounted
## Persian display layer. Internal keys, the JSONL log format and all sim logic stay English; this
## file only decides what the viewer reads. Every lookup falls back to the original text and records
## the miss in `missing`, so an untranslated key is visible in tests instead of silently wrong.

const DIGITS: Array = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
const LETTERS: Array = ["الف", "ب", "پ", "ت", "ث", "ج", "چ", "ح", "خ", "د", "ذ", "ر", "ز", "ژ", "س", "ش", "ص", "ض", "ط", "ظ", "ع", "غ", "ف", "ق", "ک", "گ"]

## Keys that were looked up and not found, name of table -> { key: true }. Read by tests/test_fa.gd.
static var missing: Dictionary = {}

# Citizen first names (WorldBuilder.NAMES, same order). A suffix letter ("Aria B") becomes a Persian letter.
const NAMES: Dictionary = {
	"Aria": "آریا", "Dara": "دارا", "Nika": "نیکا", "Kian": "کیان", "Mina": "مینا", "Arash": "آرش",
	"Sara": "سارا", "Omid": "امید", "Leila": "لیلا", "Bijan": "بیژن", "Yara": "یارا", "Tara": "تارا",
	"Soren": "سورن", "Ines": "اینس", "Milo": "میلو", "Zara": "زارا", "Hugo": "هوگو", "Noor": "نور",
	"Elias": "الیاس", "Rumi": "رومی", "Pari": "پری", "Jonas": "یوناس", "Maya": "مایا", "Cyrus": "کوروش",
	"Navid": "نوید", "Setare": "ستاره", "Kamran": "کامران", "Darya": "دریا", "Ramin": "رامین", "Sahar": "سحر",
	"Farid": "فرید", "Nilou": "نیلو", "Bardia": "بردیا", "Shirin": "شیرین", "Touraj": "تورج", "Elham": "الهام",
	"Rostam": "رستم", "Anahita": "آناهیتا", "Kaveh": "کاوه", "Parisa": "پریسا", "Sohrab": "سهراب", "Zohre": "زهره",
	"Arman": "آرمان", "Laleh": "لاله", "Behnam": "بهنام", "Golnar": "گلنار", "Vahid": "وحید", "Mitra": "میترا",
	"Sepanta": "سپنتا", "Nazanin": "نازنین", "Hooman": "هومن", "Raha": "رها", "Adele": "آدل", "Tristan": "تریستان",
	"Freya": "فریا", "Emil": "امیل", "Nora": "نورا", "Viktor": "ویکتور", "Alma": "آلما", "Otto": "اتو",
}

# Building names from data/config.json (keyed by the English name the sim uses).
const PLACES: Dictionary = {
	"Greenfield Market": "بازار سبزدشت", "Copper Cup Cafe": "کافهٔ فنجان مس", "Maple House": "خانهٔ افرا",
	"Cedar House": "خانهٔ سرو", "Willow House": "خانهٔ بید", "Birch House": "خانهٔ توس",
	"Aspen House": "خانهٔ سپیدار", "Iron Yard Gym": "باشگاه حیاط آهنین", "Hillside School": "مدرسهٔ دامنه",
	"Old Library": "کتابخانهٔ کهن", "Sunrise Farm": "مزرعهٔ سپیده‌دم", "Northgate Workshop": "کارگاه دروازهٔ شمال",
	"Starlight Cinema": "سینما ستاره‌باران", "Juniper House": "خانهٔ ارس", "Linden House": "خانهٔ نمدار",
	"Acacia House": "خانهٔ اقاقیا", "Mercy Clinic": "درمانگاه مهر", "Copper Bank": "بانک مس",
	"Grey Keep": "ارگ خاکستری", "Civic Court": "دادگاه شهر", "Founders Plaza": "میدان بنیان‌گذاران",
	"Southfield Farm": "مزرعهٔ جنوب", "Town Hall": "شهرداری", "Harbor Market": "بازار بندر",
	"Poplar House": "خانهٔ صنوبر", "Olive House": "خانهٔ زیتون", "Riverside Park": "پارک کنار رود",
	"Blue Kettle Cafe": "کافهٔ کتری آبی", "Eastgate Foundry": "ریخته‌گری دروازهٔ شرق", "Alder House": "خانهٔ توسکا",
	"Rowan House": "خانهٔ داغداغان", "Northgate Watch": "پاسگاه دروازهٔ شمال",
}

const BUILDING_TYPES: Dictionary = {
	"house": "خانه", "market": "بازار", "cafe": "کافه", "workshop": "کارگاه", "townhall": "شهرداری",
	"school": "مدرسه", "library": "کتابخانه", "gym": "باشگاه", "hospital": "بیمارستان", "bank": "بانک",
	"court": "دادگاه", "prison": "زندان", "police": "پاسگاه پلیس", "cinema": "سینما", "farm": "مزرعه",
	"park": "پارک", "plaza": "میدان",
}

# Job titles / occupations.
const JOBS: Dictionary = {
	"merchant": "فروشنده", "cook": "آشپز", "trainer": "مربی ورزش", "teacher": "معلم", "librarian": "کتابدار",
	"farmer": "کشاورز", "craftsman": "صنعتگر", "projectionist": "متصدی سینما", "doctor": "پزشک",
	"banker": "بانکدار", "guard": "نگهبان زندان", "judge": "قاضی", "clerk": "کارمند شهرداری",
	"police": "پلیس", "unemployed": "بیکار",
}

const TAGS: Dictionary = {
	"Socialite": "اجتماعی", "Hustler": "کاسب‌کار", "Kind Soul": "مهربان", "Homebody": "خانه‌دوست",
	"Explorer": "ماجراجو", "Cautious": "محتاط", "Easygoing": "آسان‌گیر",
}

const TRAITS: Dictionary = {
	"sociability": "معاشرت‌پذیری", "laziness": "تنبلی", "generosity": "بخشندگی", "greed": "طمع",
	"curiosity": "کنجکاوی", "risk": "ریسک‌پذیری", "violence": "خشونت", "loyalty": "وفاداری",
	"honesty": "صداقت", "pride": "غرور",
}

const ITEMS: Dictionary = {
	"food": "غذا", "produce": "محصول کشاورزی", "meal": "غذای آماده", "goods": "کالا",
}

const EVENT_LABELS: Dictionary = {
	"Crop blight": "آفت محصول", "Supply disruption": "اختلال در تأمین", "Export slump": "رکود صادرات",
	"Workshop contract lost": "از دست رفتن قرارداد کارگاه", "Storm": "طوفان", "Heatwave": "موج گرما",
	"Harvest festival": "جشن برداشت", "Fever outbreak": "شیوع تب", "Mayor election": "انتخابات شهردار",
	"Fire": "آتش‌سوزی",
}

# Activities as infinitives. The past tense of a Persian infinitive is the infinitive without its final
# "ن" ("خوابیدن" -> "خوابید"), so one table gives the feed ("... خوابید") and the inspector ("در حال خوابیدن").
const ACTIVITIES: Dictionary = {
	"sleep_home": "در خانه خوابیدن", "shower": "دوش گرفتن", "eat_home": "در خانه غذا خوردن",
	"cook_home": "در خانه آشپزی کردن", "grocery": "خرید خوراکی کردن", "toilet": "به دستشویی رفتن",
	"tidy_home": "خانه را مرتب کردن", "nap": "چرت زدن", "desk_office": "پشت میز کار کردن",
	"shop_sell": "فروشندگی کردن", "cook_restaurant": "در رستوران آشپزی کردن", "barista": "قهوه درست کردن",
	"nurse": "پرستاری کردن", "doctor": "طبابت کردن", "teach": "درس دادن", "police_patrol": "گشت زدن",
	"firefighter": "آتش‌نشانی کردن", "drive_bus": "اتوبوس راندن", "construction": "ساختمان‌سازی کردن",
	"factory_line": "در خط تولید کار کردن", "manage": "مدیریت کردن", "bank_clerk": "در بانک کار کردن",
	"read_book": "کتاب خواندن", "school_class": "در کلاس درس نشستن", "university": "در دانشگاه درس خواندن",
	"library_study": "در کتابخانه مطالعه کردن", "skill_course": "دورهٔ مهارتی گذراندن", "cafe_sit": "در کافه نشستن",
	"restaurant_meal": "در رستوران غذا خوردن", "gym_workout": "در باشگاه ورزش کردن", "park_walk": "در پارک قدم زدن",
	"park_run": "در پارک دویدن", "picnic": "پیک‌نیک کردن", "cinema": "فیلم دیدن", "bar_night": "شب‌نشینی کردن",
	"club_dance": "رقصیدن", "concert": "به کنسرت رفتن", "boardgame": "بازی رومیزی کردن",
	"read_park": "در پارک کتاب خواندن", "chat": "گپ زدن", "date": "به قرار رفتن", "gift": "هدیه دادن",
	"confess_love": "ابراز عشق کردن", "kiss": "بوسیدن", "marry": "ازدواج کردن", "invite_home": "به خانه دعوت کردن",
	"divorce": "طلاق گرفتن", "argue": "بحث کردن", "fight": "دعوا کردن", "steal": "دزدی کردن",
	"pickpocket": "جیب‌بری کردن", "scam": "کلاهبرداری کردن", "vandalize": "خرابکاری کردن", "arson": "آتش زدن",
	"murder": "قتل کردن", "arrest": "دستگیر کردن", "trial": "دادرسی کردن", "bribe": "رشوه دادن",
	"hospital_visit": "به بیمارستان رفتن", "take_medicine": "دارو خوردن", "recover": "بهبود یافتن",
	"funeral": "در مراسم ختم شرکت کردن", "family_dinner": "شام خانوادگی خوردن", "baby_care": "از نوزاد مراقبت کردن",
	"play_with_child": "با بچه بازی کردن", "drive_car": "رانندگی کردن", "bus_ride": "با اتوبوس رفتن",
	"taxi": "با تاکسی رفتن", "park_car": "ماشین پارک کردن",
}

const CRIMES: Dictionary = {
	"steal": "دزدی", "pickpocket": "جیب‌بری", "scam": "کلاهبرداری", "vandalize": "خرابکاری",
	"arson": "آتش‌سوزی عمدی", "murder": "قتل", "bribe": "رشوه", "fight": "نزاع",
}

const REASONS: Dictionary = {
	"no_food": "نبود غذا", "starvation": "گرسنگی", "exhaustion": "خستگی مفرط", "old_age": "پیری",
	"murdered_non_graphic": "قتل", "accident": "حادثه", "low_funds": "کمبود پول", "unemployed": "بیکاری",
	"expenses_exceed_income": "خرج بیشتر از درآمد", "low_income": "درآمد کم", "employer_out_of_cash": "نداشتن پول کارفرما",
	"healthy_cash": "نقدینگی خوب", "low_cash": "نقدینگی کم", "business_deadlock": "بن‌بست کسب‌وکار",
	"recovery": "بهبود وضع", "shortage_stockup": "ذخیره‌سازی در کمبود", "stocking_up": "انبار کردن",
	"friend_in_need": "دوست نیازمند", "drawn_together": "نزدیک شدن به هم", "drifted_apart": "دور شدن از هم",
	"conflict": "درگیری", "in_love": "عشق", "grew_apart": "فاصله گرفتن", "married_couple": "زوج متأهل",
	"rent_arrears": "اجارهٔ عقب‌افتاده", "paid_in_full": "پرداخت کامل", "next_day": "روز بعد",
	"not_guilty": "بی‌گناهی", "prison_capacity": "پر بودن زندان", "sentence_served": "پایان محکومیت",
	"tight_race": "رقابت تنگاتنگ", "won_vote": "برد در رأی‌گیری", "murder_investigation": "تحقیق دربارهٔ قتل",
	"murder_witnessed": "دیده شدن قتل", "arson_limited_damage": "آتش‌سوزی عمدی با خسارت محدود",
	"failed_corruption": "رشوهٔ ناموفق", "corruption_succeeded": "رشوهٔ موفق", "intersection": "چهارراه",
	"no_survivors": "بازمانده‌ای نماند", "newcomer": "تازه‌وارد", "low_health": "سلامت پایین",
	"target_entered_building": "طرف مقابل داخل ساختمان رفت", "target_far": "طرف مقابل دور شد",
	"target_escaped": "رد طرف مقابل گم شد", "target_gone": "طرف مقابل ناپدید شد",
	"victim_not_there_at_end": "کسی برای این کار نمانده بود", "pursuit_lost_route": "مسیری به طرف مقابل نبود",
	"partner_no_show": "شریک نیامد",
	# Reasons attached to activities (Decision/Activities) and to world events.
	"food_shortage": "کمبود غذا", "storm": "طوفان", "routine": "طبق عادت", "job_search": "جستوجوی کار",
	"produce": "تولید", "for_fun": "تفریح", "for_hunger": "گرسنگی", "work": "کار", "for_meaning": "معنا",
	"business_distress": "درماندگی کسبوکار", "routine_and_broke": "طبق عادت و بیپولی",
	"for_hunger_and_broke": "گرسنگی و بیپولی", "for_fun_and_broke": "تفریح و بیپولی",
	"food": "غذا", "wage_cut": "کاهش دستمزد",
	"for_social": "معاشرت", "unpaid_wages": "حقوق پرداختنشده",
}

# Reasons that arrive as "<prefix>_<crime>" ("police_witnessed_steal", "convicted_murder", "evidence_scam").
const REASON_PREFIXES: Dictionary = {
	"police_witnessed_": "پلیس شاهد %s بود", "convicted_": "محکومیت به‌خاطر %s", "evidence_": "شواهد %s",
}

const MEMORIES: Dictionary = {
	"jailed": "به زندان افتاد", "good_chat": "گفت‌وگوی خوب", "hired": "استخدام شد", "conflict": "درگیری",
	"friend_made": "دوست پیدا کرد", "fired": "اخراج شد", "fell_in_love": "عاشق شد", "kindness": "مهربانی دید",
	"helped": "کمک کرد", "hunger_crisis": "بحران گرسنگی", "married": "ازدواج کرد", "lost_spouse": "همسرش را از دست داد",
	"evicted": "از خانه بیرون شد", "strike": "اعتصاب", "treated": "درمان شد", "good_meal": "غذای خوب",
	"bribe_success": "رشوهٔ موفق", "elected_mayor": "شهردار شد", "was_harmed": "آسیب دید",
	"hurt_someone": "به کسی آسیب زد", "festival": "جشن", "no_jobs": "نبود شغل", "theft_caught": "دزدی‌اش لو رفت",
	"paid_on_credit": "نسیه پرداخت کرد", "unpaid": "حقوقش پرداخت نشد", "car_crash": "تصادف",
}

const GOALS: Dictionary = {
	"relax": "استراحت و آرامش", "find_job": "پیدا کردن کار", "save_money": "پس‌انداز پول",
	"stock_food": "ذخیرهٔ غذا", "make_friends": "دوست‌یابی", "explore": "گشت و گذار",
}

const RELATIONS: Dictionary = {
	"friend": "دوست", "rival": "رقیب", "acquaintance": "آشنا", "stranger": "غریبه",
	"partner": "شریک عاطفی", "enemy": "دشمن",
}

# Steps of a relationship arc (Director.ARC_STEPS), shown in the story timeline.
const ARC_STEPS: Dictionary = {
	"fell_in_love": "عاشق شدن", "married": "ازدواج", "conflict_escalated": "مشاجره", "rivalry": "رقابت",
	"broke_up": "جدایی", "divorced": "طلاق",
}

const NEWS: Dictionary = {
	"heard_crime": "شنیده شد %s مرتکب جرم شده", "heard_wedding": "شنیده شد %s ازدواج کرده",
}

# Feed sentences. {who} is the actor; the other placeholders come from the event's details.
const TEMPLATES: Dictionary = {
	"eat": "{who} غذا خورد", "eat_out": "{who} بیرون غذا خورد", "buy_food": "{who} غذا خرید",
	"hired": "{who} در {employer} به‌عنوان {job} استخدام شد",
	"lost_job": "{who} از شغل {job} در {employer} اخراج شد",
	"quit_job": "{who} از شغل {job} در {employer} استعفا داد",
	"changed_job": "{who} از {old_employer} به {new_employer} رفت ({new_job})",
	"wage_cut": "{employer} دستمزد را کاهش داد", "wage_raised": "{employer} دستمزد را بالا برد",
	"important_purchase": "{who} {qty} واحد {item} خرید",
	"low_funds": "{who} پولش ته کشید", "rent_arrears": "{who} در پرداخت اجاره عقب افتاد",
	"wages_unpaid": "{who} حقوقش را نگرفت؛ {employer} پول نداشت",
	"stock_depleted": "{item} در {building} تمام شد", "stock_restored": "{building} دوباره {item} تأمین کرد",
	"conflict_escalated": "{who} و {with} به مشاجرهٔ جدی رسیدند",
	"dispatched": "{who} برای دستگیری {suspect} راه افتاد",
	"contact_aborted": "{who} از این کار منصرف شد ({reason})",
	"first_friendship": "{who} اولین دوستش را پیدا کرد: {with}",
	"friendship_formed": "{who} و {with} دوست شدند", "friendship_ended": "دوستی {who} و {with} تمام شد",
	"rivalry": "{who} و {with} رقیب شدند",
	"theft_caught": "{who} هنگام دزدی در {place} گیر افتاد",
	"took_food_unpaid": "{who} از {place} غذا برداشت و پولی نداد",
	"helped_friend": "{who} به {recipient} کمک کرد", "hunger_crisis": "{who} گرسنه است و غذایی ندارد",
	"died": "{who} درگذشت (علت: {reason})", "building_fire": "در {place} آتش‌سوزی شد",
	"mayor_elected": "{who} شهردار شد", "elected_mayor": "{who} شهردار شد",
	"fell_in_love": "{who} عاشق {with} شد", "broke_up": "{who} از {with} جدا شد",
	"event_started": "{label} شروع شد", "event_ended": "{label} تمام شد", "day_ended": "پایان روز",
	"lock_loan": "خزانه برای رهایی {employer} از بن‌بست وام داد",
	"wage_debt_repaid": "{employer} بدهی حقوق را پرداخت کرد",
	"strike": "کارکنان {employer} اعتصاب کردند", "married": "{who} با {partner} ازدواج کرد",
	"divorced": "{who} و {partner} طلاق گرفتند", "child_born": "{who} صاحب فرزند شد",
	"evicted": "{who} به‌خاطر اجاره از خانه بیرون شد و به {new_home} رفت",
	"loan_repaid": "{who} وامش را تسویه کرد", "took_loan": "{who} از {bank} وام گرفت",
	"treated": "{who} در {hospital} درمان شد", "car_crash": "{who} تصادف کرد",
	"city_empty": "شهر خالی شد؛ کسی زنده نماند", "moved_in": "{who} به شهر آمد",
	"crime_reported": "{who} مرتکب {crime} شد", "arrested": "{who} دستگیر شد",
	"trial_scheduled": "دادگاه {who} برای فردا تعیین شد", "trial_verdict": "{who} در دادگاه {verdict}",
	"released": "{who} آزاد شد", "sentenced": "{who} به {days} روز زندان محکوم شد",
	"investigation_started": "دربارهٔ قتل {victim} تحقیق شروع شد", "funeral": "مراسم ختم {who} برگزار شد",
	"bribe_attempt": "{who} به یک مقام رسمی رشوه داد ({reason})",
}

const UI: Dictionary = {
	"live_feed": "رویدادهای شهر", "trends": "روند شهر (ساعتی؛ هر خط با بیشینهٔ خودش مقیاس شده)",
	"report_title": "گزارش شبیه‌سازی", "export_md": "خروجی .md", "close": "بستن",
	"crisis_title": "ایجاد بحران", "crisis_hint": "تو جهان را عوض می‌کنی؛ شهروندان خودشان واکنش نشان می‌دهند.",
	"days_short": "روز", "active": "فعال", "days_left": "روز مانده",
	"mayor": "شهردار", "jail": "زندان", "empty": "خالی",
	"series_food": "غذا", "series_employed": "شاغلان", "series_money": "میانگین پول", "series_hunger": "میانگین سیری",
	"idle": "بیکار و منتظر", "heading_to": "در راه", "action": "کار", "goal": "هدف", "deceased": "درگذشته",
	"hunger": "سیری", "energy": "انرژی", "social": "معاشرت", "health": "سلامت",
	"personality": "شخصیت", "relationships": "روابط", "memories": "خاطره‌ها", "none_yet": "هنوز نیست",
	"employment": "اشتغال", "city_overview": "نمای کلی شهر",
	"vol_Music": "صدای موسیقی", "vol_Ambient": "صدای محیط", "vol_SFX": "جلوه‌های صوتی",
	"shift_open": "باز (کارکنان حاضرند)", "shift_closed": "تعطیل", "shift_empty": "شیفت شروع شده، کسی نیست",
	"town_hall_note": "خزانه حقوق کارمندان و کارهای عمومی را می‌پردازد؛ از اجاره و مالیات فروش پر می‌شود.",
	"toast_start": "بذر %d  ·  C دوربین، G پنل شهرداری، H پنهان کردن رابط، کلیک روی شهروند",
	"toast_story": "داستان ذخیره شد: ", "toast_arc": "قوس داستانی: ", "toast_photo": "عکس: ",
	"toast_shot_next": "صحنهٔ بعدی: %s", "toast_shot_prev": "صحنهٔ قبلی: %s", "toast_shot_lock": "قفل دوربین %s",
	"toast_caption": "زیرنویس: %s",
	"toast_report": "گزارش ذخیره شد: ", "toast_sound": "صدا: %s", "toast_quality": "کیفیت تصویر: %s",
	"toast_camera": "دوربین: %s", "toast_dof": "عمق میدان: %s", "toast_postfx": "افکت تصویر: %s",
	"toast_dof_needs": "عمق میدان به رندرر Forward+ نیاز دارد",
	"toast_select_first": "اول یک شهروند را انتخاب کن، بعد F برای دنبال کردن",
	"toast_event": "بحران شروع شد: %s", "toast_saved": "ذخیره شد: user://saves/quicksave.json",
	"toast_save_failed": "ذخیره نشد", "toast_no_save": "ذخیرهٔ معتبری پیدا نشد",
	"toast_loaded": "بارگذاری شد (روز %d)", "toast_new_city": "شهر تازه، بذر %d",
	"on": "روشن", "off": "خاموش",
	"quality_Low": "کم", "quality_Medium": "متوسط", "quality_High": "زیاد",
	"mode_Free": "آزاد", "mode_Follow": "دنبال‌کردن", "mode_Orbit": "چرخشی", "mode_Director": "کارگردان",
	"city_empty_toast": "شهر خالی شد",
	"help": "برای بررسی روی شهروند یا ساختمان کلیک کن. Space توقف، ۱ تا ۵ سرعت، M صدا، T خروجی داستان، F12 حالت عکس، Q کیفیت (کم/متوسط/زیاد)، C حالت دوربین، F دنبال کردن، H پنهان کردن رابط، P افکت تصویر، V عمق میدان، F5 ذخیره، F9 بارگذاری، Tab نمودارها، E بحران، R گزارش، N نام‌ها، J صحنهٔ بعدی، K صحنهٔ قبلی، L قفل دوربین، S زیرنویس، چرخ ماوس زوم، کشیدن با راست‌کلیک جابه‌جایی.",
}


# ------------------------------------------------------------------ helpers
static func _miss(table: String, key: String) -> void:
	if key == "":
		return
	var bucket: Dictionary = missing.get(table, {})
	bucket[key] = true
	missing[table] = bucket


static func _lookup(table: String, dict: Dictionary, key: String) -> String:
	if dict.has(key):
		return str(dict[key])
	_miss(table, key)
	return key


## Latin digits to Persian digits, and a decimal point between digits to the Persian decimal separator.
static func digits(s: String) -> String:
	var out: String = ""
	var n: int = s.length()
	for i in n:
		var code: int = s.unicode_at(i)
		if code >= 48 and code <= 57:
			out += str(DIGITS[code - 48])
		elif code == 46 and i > 0 and i < n - 1 and s.unicode_at(i - 1) >= 48 and s.unicode_at(i - 1) <= 57 and s.unicode_at(i + 1) >= 48 and s.unicode_at(i + 1) <= 57:
			out += "٫"
		else:
			out += s.substr(i, 1)
	return out


static func t(key: String) -> String:
	return _lookup("ui", UI, key)


static func person(n: String) -> String:
	if n == "":
		return n
	if NAMES.has(n):
		return str(NAMES[n])
	var sp: int = n.rfind(" ")
	if sp > 0 and n.length() - sp == 2:
		var base: String = n.substr(0, sp)
		var idx: int = n.unicode_at(sp + 1) - 65
		if NAMES.has(base) and idx >= 0 and idx < LETTERS.size():
			return "%s %s" % [str(NAMES[base]), str(LETTERS[idx])]
	_miss("names", n)
	return n


static func place(n: String) -> String:
	if n == "" or n == "-" or n == "?":
		return n
	return _lookup("places", PLACES, n)


static func building_type(k: String) -> String:
	return _lookup("building_types", BUILDING_TYPES, k)


static func job(k: String) -> String:
	return _lookup("jobs", JOBS, k)


static func tag(k: String) -> String:
	return _lookup("tags", TAGS, k)


static func trait_name(k: String) -> String:
	return _lookup("traits", TRAITS, k)


static func item(k: String) -> String:
	return _lookup("items", ITEMS, k)


static func event_label(k: String) -> String:
	return _lookup("event_labels", EVENT_LABELS, k)


## Video time as M:SS for the narration and highlights tables. The caller passes the frame clock
## (main.clock), which is real seconds of footage and already accounts for the sim speed.
static func video_stamp(sec: float) -> String:
	var t := int(maxf(sec, 0.0))
	return digits("%d:%02d" % [t / 60, t % 60])


# The non-activity events the director camera can cut to (titles for the J/K toasts).
const SHOT_LABELS: Dictionary = {
	"building_fire": "آتش‌سوزی ساختمان", "arrested": "بازداشت", "trial_verdict": "حکم دادگاه",
	"sentenced": "محکومیت", "lost_job": "از دست دادن کار", "died": "مرگ",
}


static func shot_label(k: String) -> String:
	return _lookup("shot_labels", SHOT_LABELS, k)


static func goal(k: String) -> String:
	return _lookup("goals", GOALS, k)


static func relation(k: String) -> String:
	return _lookup("relations", RELATIONS, k)


static func crime(k: String) -> String:
	return _lookup("crimes", CRIMES, k)


## Persian infinitive of an activity id ("در خانه خوابیدن").
static func activity(id: String) -> String:
	return _lookup("activities", ACTIVITIES, id)


## Third-person past tense: the infinitive minus its final "ن".
static func activity_past(id: String) -> String:
	var inf: String = activity(id)
	return inf.substr(0, inf.length() - 1) if inf.ends_with("ن") else inf


static func memory(k: String) -> String:
	if MEMORIES.has(k):
		return str(MEMORIES[k])
	if ACTIVITIES.has(k):
		return str(ACTIVITIES[k])
	_miss("memories", k)
	return k


static func reason(k: String) -> String:
	if k == "":
		return ""
	if REASONS.has(k):
		return str(REASONS[k])
	for p in REASON_PREFIXES:
		var pre: String = str(p)
		if k.begins_with(pre):
			var cr: String = k.substr(pre.length())
			return str(REASON_PREFIXES[p]) % (str(CRIMES[cr]) if CRIMES.has(cr) else cr)
	_miss("reasons", k)
	return k


static func arc_step(k: String) -> String:
	return _lookup("arc_steps", ARC_STEPS, k)


static func news_line(subject: String, kind: String, wrong: bool) -> String:
	var who: String = person(subject)
	var body: String = (str(NEWS[kind]) % who) if NEWS.has(kind) else "%s: %s" % [who, kind]
	if not NEWS.has(kind):
		_miss("news", kind)
	return ("؟ " if wrong else "") + body


## The people a logged event is about, for the narration table: the actor first, then whoever the
## details name. A building event has no actor, so it falls back to the place it happened in.
static func event_people(e: Dictionary) -> String:
	var names: Array = []
	var who := str(e.get("actor_name", ""))
	if who != "":
		names.append(person(who))
	var d: Dictionary = e.get("details", {})
	for k in ["with", "partner", "recipient", "victim", "suspect", "judge"]:
		if d.has(k):
			var p := person(str(d[k]))
			if p != "" and not names.has(p):
				names.append(p)
	if names.is_empty():
		for k in ["place", "building"]:
			var raw := str(d.get(k, ""))
			if raw != "" and raw != "-":
				names.append(place(raw))
				break
	return "، ".join(names)


## One sentence for the live feed, the day card and toasts. Unknown actions fall back to the raw
## action text (and are recorded in `missing`), so nothing is hidden.
static func describe(e: Dictionary) -> String:
	var raw: String = str(e.get("action", ""))
	var d: Dictionary = e.get("details", {})
	var vals: Dictionary = {"who": person(str(e.get("actor_name", "")))}
	for k in d:
		var key: String = str(k)
		var v: String = str(d[k])
		if key in ["with", "partner", "recipient", "victim", "judge", "suspect"]:
			vals[key] = person(v)
		elif key in ["employer", "old_employer", "new_employer", "place", "building", "hospital", "bank", "prison", "court", "new_home", "name"]:
			vals[key] = person(v) if key == "name" else place(v)
		elif key in ["job", "old_job", "new_job"]:
			vals[key] = job(v)
		elif key == "item":
			vals[key] = item(v)
		elif key == "label":
			vals[key] = event_label(v)
		elif key == "crime":
			vals[key] = crime(v)
		elif key == "verdict":
			vals[key] = "مجرم شناخته شد" if v == "guilty" else "تبرئه شد"
		elif typeof(d[k]) != TYPE_DICTIONARY:
			vals[key] = v
	vals["reason"] = reason(str(e.get("reason", "")))
	var text: String = ""
	if TEMPLATES.has(raw):
		text = str(TEMPLATES[raw])
	elif str(e.get("type", "")) == "activity_event" and ACTIVITIES.has(raw):
		text = "{who} " + activity_past(raw)
		# Activities with no place carry "-" as their sentinel; printing it puts a stray "(-)" in the story.
		var where: String = str(vals.get("place", ""))
		if where != "" and where != "-":
			text += " (%s)" % where
	else:
		_miss("actions", raw)
		text = "{who} " + raw.replace("_", " ")
		if str(vals["reason"]) != "":
			text += " (%s)" % str(vals["reason"])
	for k in vals:
		text = text.replace("{%s}" % str(k), str(vals[k]))
	var re: RegEx = RegEx.new()
	re.compile("\\{[a-z_]+\\}")
	text = re.sub(text, "؟", true)
	return digits(text.strip_edges())
