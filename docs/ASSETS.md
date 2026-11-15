# دارایی‌های خارجی (Assets)

هر فایل خارجی با منبع و مجوز. طبق بند ۱۱ سند، فقط CC0 / CC-BY / OFL.

| فایل | نوع | منبع | مجوز |
|---|---|---|---|
| `assets/fonts/Vazirmatn-Regular.ttf` | فونت فارسی | https://github.com/rastikerdar/vazirmatn | SIL Open Font License 1.1 (`assets/fonts/OFL.txt`) |
| `assets/fonts/Vazirmatn-Bold.ttf` | فونت فارسی (ضخیم) | همان مخزن | SIL Open Font License 1.1 |
| `assets/icons/*.svg` (۱۳ عدد) | آیکون خطی HUD | نوشته‌شده در همین مخزن به سبک Lucide (stroke 2، viewBox 24) | ISC — همان متن مجوز Lucide؛ کدِ خودِ پروژه |
| `assets/models/_test_citizen.glb` | مثلث تست ۴۴۸ بایتی | ساخته‌شده در همین مخزن | CC0 / مال خود پروژه — **آرت نیست**، فقط fixture تست |
| `assets/audio/*.ogg` و `sfx_chime.wav` | تن تست (sine/noise) | تولید با ffmpeg از منبع lavfi | CC0 / مال خود پروژه — **موسیقی نیست**، فقط اثبات مسیر بارگذاری |

## آیکون‌ها

`assets/icons/` شامل ۱۳ SVG خطی است: `city, people, money, food, mood, events, charts, report,
save, load, new, play, pause`. همه با stroke و بدون کاراکتر یونیکد نمادی، پس به گلیف فونت وابسته
نیستند. هر کدام حذف شود، HUD بدون آیکون و بدون خطا بالا می‌آید (`hud._icon()` رشتهٔ خالی
برمی‌گرداند).

دانلود pack آمادهٔ Kenney انجام نشد چون شبکه به `kenney.nl` (۴۰۳)، `opengameart.org` (بدون پاسخ) و
`raw.githubusercontent.com` (بدون پاسخ) دسترسی ندارد. آیکون‌های بالا در همان سبک و با همان مجوز
ISC نوشته شدند تا نیازی به دانلود نباشد.

## مدل‌ها

`data/models.json` نگاشت نوع→مسیر `.glb` است. الان هیچ مدل هنری وجود ندارد، پس همهٔ شهروندها و
ساختمان‌ها procedural می‌مانند. کافی است فایل را در `assets/models/` بگذارید و مسیرش را در
`data/models.json` بنویسید؛ بدون تغییر کد جایگزین می‌شود. فایل غایب = fallback procedural، بدون خطا.

## صدا (فاز F)

دو لایه دارد:

1. **synth داخلی** — `src/ui/sound.gd` در استارت‌آپ همهٔ صداها را با PCM می‌سازد (بدون فایل، بدون مجوز).
2. **فایل خارجی اختیاری** — `data/audio.json` هر کانال را به یک فایل نگاشت می‌کند: `music.day`,
   `music.night`, `ambient.rain`, `ambient.hum` و ۲۴ کلید `sfx.*`. فایل موجود → جای synth را
   می‌گیرد؛ فایل غایب → همان کانال با synth کار می‌کند و هیچ خطایی چاپ نمی‌شود.

خواندن با `AudioStreamOggVorbis.load_from_file` / `AudioStreamWAV.load_from_file` است، نه
`load()`، چون فایل صوتی تازه بدون اجرای editor فایل `.import` ندارد و `load()` بی‌صدا null
برمی‌گرداند.

فایل‌های تست فعلی (`assets/audio/music_day.ogg`، `music_night.ogg`، `ambient_rain.ogg`،
`sfx_chime.wav`) با ffmpeg از `lavfi` ساخته شده‌اند تا مسیر بارگذاری با فایل واقعی اثبات شود.
این‌ها **موسیقی نیستند**؛ قبل از انتشار با فایل‌های CC0 واقعی جایگزین و در همین جدول ثبت شوند:

| کلید | فایل | منبع پیشنهادی |
|---|---|---|
| `music.day` / `music.night` | `music_day.ogg`, `music_night.ogg` | Pixabay (CC0) یا incompetech (CC-BY) |
| `ambient.rain` / `ambient.hum` | `ambient_rain.ogg`, `ambient_city.ogg` | freesound.org با فیلتر CC0 |
| `sfx.*` (۲۴ کلید) | مطابق `data/audio.json` | Kenney Audio (CC0) |

## فونت — گلیف‌ها

Vazirmatn این‌ها را دارد و UI از آن‌ها استفاده می‌کند: `• · × ۱ ، ؟ % / —`. گلیف‌های تزئینی
`◈ ▸ →` در فونت **نیستند** ولی در کد هم استفاده **نمی‌شوند** (بررسی شد)؛ پس ادعای «آیکون HUD
tofu می‌شود» درست نبود. `tests/test_assets.gd` این را قفل می‌کند.
