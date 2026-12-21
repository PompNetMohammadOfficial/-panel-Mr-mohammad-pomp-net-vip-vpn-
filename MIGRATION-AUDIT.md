# ممیزی مهاجرت Jinx به POMP NET MOHAMMAD

## دامنه و نتیجه

- مبدأ بررسی‌شده: [`JinxXv/Jinx_3x-ui`](https://github.com/JinxXv/Jinx_3x-ui)، commit `619927a6c1c78719ff82cabfa67cb7d78aacec59` (۲۳ فایل tracked).
- مقصد بررسی‌شده: `PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-`، commit `7fb9fbd8a309c933d2145074662b5393a526012a`.
- هر دو Dockerfile هستهٔ پنل را از `MHSanaei/3x-ui`، برچسب `v2.9.4` می‌سازند. مخزن Jinx سورس backend یا schema دیتابیس 3x-ui را در خود ندارد؛ کد هسته، API، Xray و مهاجرت‌های schema در build از upstream دریافت می‌شوند.
- مقصد در commit بررسی‌شده، هستهٔ اصلی را حفظ کرده و قالب‌ها، راه‌اندازی، پراکسی و رابط مدیریت POMP را به آن اضافه می‌کند. بازنویسی backend یا جایگزینی هسته انجام نشده است.

## موجودی مبدأ

| فایل‌ها | مسئولیت |
|---|---|
| `Dockerfile`, `entrypoint.sh`, `Caddyfile`, `railway.json` | ساخت هستهٔ upstream، مقداردهی اولیهٔ SQLite، ایجاد دو inbound نمونهٔ VLESS، تنظیم مسیرهای HTTP و استقرار Railway |
| `index.html`, `subpage.html`, `sjTelegram.html` | داشبورد سفارشی، صفحهٔ اشتراک و component تلگرام؛ عملیات اصلی پنل/API از هستهٔ 3x-ui می‌آید |
| `landing.html`, `landing.min.html`, `README.md`, `SETUP-FA.md`, `about.txt` | صفحهٔ معرفی و راهنمای نصب |
| `banner.svg`, `divider.svg`, `emblem.svg`, `h-features.svg`, `h-join-jinx.svg`, `h-routes.svg`, `h-security.svg`, `h-setup.svg`, `h-subscription.svg` | گرافیک‌ها و هویت دیداری Jinx |
| `LICENSE`, `NOTICE` | مجوز و انتساب‌های قانونی |

مخزن مبدأ فایل backend مستقل، migrationهای اختصاصی schema، suite تست یا پایگاه دادهٔ عملیاتی ندارد. پنل، مدیریت مدیر/کلاینت/اینباند، APIهای Xray، تولید کانفیگ و اشتراک را از نسخهٔ upstream 3x-ui می‌گیرد. راه‌انداز مبدأ در نصب تازه رمز `admin` را به‌کار می‌برد و دو inbound نمونهٔ VLESS روی WebSocket (`/jinx`) و XHTTP (`/jinx-x`) می‌سازد.

## تطبیق قابلیت‌ها

| قابلیت مبدأ | پیاده‌سازی مقصد | وضعیت و مرز تأیید |
|---|---|---|
| ورود مدیر و پنل 3x-ui | هستهٔ همان نسخهٔ upstream با قالب ورود POMP | مسیر ورود واقعی است؛ در نصب تازه رمز تصادفی ساخته می‌شود و اطلاعات مدیر دیتابیس موجود با متغیر محیطی جایگزین نمی‌شود |
| مدیریت کاربر/کلاینت، inbound، ترافیک و انقضا | API و دیتابیس اصلی SQLite در `/etc/x-ui/x-ui.db` | مدیریت کاربر در این معماری، ایجاد کلاینت VPN توسط مدیر است؛ ثبت‌نام عمومی و خودکارِ کاربران فعال نیست |
| VLESS و پروتکل‌ها/ترنسپورت‌های پشتیبانی‌شدهٔ Xray | هستهٔ upstream حفظ شده؛ دو inbound پیش‌فرض VLESS/WS و VLESS/XHTTP هستند | اتصال‌های سفارشی کاربر حذف نمی‌شوند؛ فقط inboundهای مدیریت‌شده تنظیم اولیه می‌گیرند |
| کانفیگ، QR و لینک اشتراک | سازوکار native پنل/اشتراک به‌همراه رابط POMP | آزمون CI روی نمونهٔ موقت، VLESS URI/Base64 و PNG محلی را بررسی می‌کند؛ اتصال واقعی به کلاینت بیرونی تأیید نشده است |
| اشتراک متنی، JSON و Clash | سرویس native 3x-ui پشت Caddy | endpointها در Docker smoke test بررسی می‌شوند؛ تبدیل/سازگاری هر نسخهٔ کلاینت جداگانه تست نشده است |
| API و آمار | API هستهٔ واقعی؛ کنترل‌پلین POMP به API همان هسته متصل می‌شود | تست یکپارچهٔ CI، وضعیت، کلاینت، اشتراک و آمار را از core می‌خواند؛ دادهٔ نمایشی/نمونه به‌عنوان آمار زنده استفاده نمی‌شود |
| پشتیبانی و اطلاعیه | صفحات و componentهای برندشدهٔ POMP | مسیر اطلاعیه در smoke test بررسی می‌شود؛ اتصال بیرونی Telegram یا سامانهٔ پشتیبانی اثبات نشده است |
| دادهٔ پایدار و راه‌اندازی | Docker چندمرحله‌ای، Railway، Volume در `/etc/x-ui` | پیش از migration از دیتابیس موجود backup سازگار گرفته و integrity آن بررسی می‌شود؛ مسیر rollback، بازگردانی backup تأییدشده است، نه downgrade خودکار schema |
| برند و رابط فارسی | قالب ورود، داشبورد، اشتراک و صفحات POMP | جایگزینی برند در UI انجام شده؛ `LICENSE`، `NOTICE` و انتساب لازم upstream حفظ می‌شوند |

## ایمنی داده و تست

- در مخزن‌ها فایل دیتابیس عملیاتی یا اطلاعات ورود production وجود ندارد؛ در این ممیزی به هیچ دیتابیس یا Volume عملیاتی دسترسی داده یا تغییری اعمال نشد.
- تنظیم migration مقصد قبل از اجرای `x-ui migrate` از دیتابیس موجود با SQLite backup API نسخه می‌گیرد، `PRAGMA integrity_check` را بررسی می‌کند و در صورت شکست متوقف می‌شود. در تست CI، فقط دیتابیس و دادهٔ آزمایشی دورریختنی استفاده می‌شود.
- workflowهای `Docker build and runtime smoke test` و `POMP NET embedded Jinx integration` روی commit مقصد `7fb9fbd8a309c933d2145074662b5393a526012a` با نتیجهٔ موفق ثبت شده‌اند. این تست‌ها login، API، ایجاد/ویرایش/تمدید/حذف کلاینت، اشتراک VLESS، QR و restart/backup را در محیط موقت بررسی می‌کنند.
- اتصال واقعی V2RayNG، ارتباط شبکه‌ای Xray از اینترنت، ورود به سرویس Railway زنده و خطای Cloudflare Worker 1101 در این محیط آزمایش نشده‌اند. برای بررسی 500/1101 به URL و logهای deployment نیاز است؛ هیچ deployment موفقی ادعا نمی‌شود.
- Docker build محلی در این محیط به resolve نشدن DNS داخل build container برای mirror آلپاین نرسید؛ نتیجهٔ build محلی ناموفق/مسدود است و با اجرای موفق workflowهای GitHub روی commit بالا جایگزین ادعا نمی‌شود.

## محدودیت‌های محصول

این پنل عمومیِ خودثبت‌نام نیست؛ مدیر احراز هویت‌شده کاربران/کلاینت‌های VPN را می‌سازد. اگر منظور از «ثبت‌نام کاربر» ایجاد حساب کاربری مستقل و self-service است، آن قابلیت در پیاده‌سازی موجود نیست و نباید بدون تصمیم محصول و طراحی کنترل سوءاستفاده فعال شود. همچنین backup پیش از migration امکان بازگردانی امن می‌دهد، اما downgrade خودکار و دوسویهٔ schema upstream ادعا نمی‌شود.
