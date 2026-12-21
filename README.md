<div align="center">

<img src="./banner.svg" alt="POMP NET MOHAMMAD" width="100%"/>

<img src="./emblem.svg" alt="POMP NET MOHAMMAD emblem" width="150"/>

# POMP NET MOHAMMAD

**NETWORK · AUTOMATION · DIGITAL ENGINEERING**

فراتر از اتصال؛ مهندسیِ تجربه‌های دیجیتال

[کانال رسمی](https://t.me/pompnet) · [پشتیبانی](https://t.me/NovaTunneli) · [مخزن GitHub](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-)

</div>

---

## معرفی پروژه

این مخزن توزیع پنل مدیریت اتصال با رابط و هویت بصری **POMP NET MOHAMMAD** است. هستهٔ پنل از **3x-ui v2.9.4** ساخته می‌شود و لایهٔ استقرار Docker، پراکسی Caddy و قالب‌های اختصاصی POMP NET به آن اضافه شده‌اند.

نام محصول، صفحهٔ ورود، صفحات پنل و برچسب‌های اینباند برای کاربر نهایی POMP NET MOHAMMAD هستند. فایل‌های مجوز و NOTICE منشأ کدهای متن‌باز را حفظ می‌کنند؛ این انتساب قانونی با برند محصول تفاوت دارد.

## امکانات موجود در کد

- رابط ورود اختصاصی POMP NET MOHAMMAD با نمایش واکنش‌گرا برای موبایل.
- هستهٔ واقعی پنل 3x-ui v2.9.4؛ نه داشبورد آماری ساختگی.
- اجرای پنل و Caddy در یک کانتینر Docker.
- مسیرهای VLESS WebSocket و XHTTP از طریق reverse proxy.
- endpointهای اشتراک، JSON و Clash هستهٔ پنل.
- ایجاد اینباندهای اولیهٔ مدیریت‌شده با نام‌های:
  - 💎 **POMP NET MOHAMMAD | VIP · VLESS WS**
  - ⚡ **POMP NET MOHAMMAD | PREMIUM · VLESS XHTTP**
- نگهداری SQLite در `/etc/x-ui/x-ui.db`.
- تهیهٔ نسخهٔ پشتیبان و بررسی integrity دیتابیس پیش از Migration دیتابیس موجود.
- عدم بازنشانی اعتبارنامهٔ مدیر موجود در زمان ارتقای دیتابیس.
- تلاش برای حفظ شناسه‌ها، UUIDها، پورت‌ها، مسیرها و تنظیمات انتقال در فرایند برندسازی.

## مرز قابلیت‌ها — شفاف و بدون ادعای نمایشی

این مخزن در وضعیت فعلی یک توزیع Docker/Railway از هستهٔ 3x-ui است. **سرویس مستقل FastAPI، API اختصاصی CRUD گروه‌ها، ثبت‌نام عمومی مشتری یا چرخهٔ عمر کاربر سفارشی جدا از امکانات خود هسته در این کد پیاده‌سازی نشده است.** این موارد نباید به‌عنوان قابلیت آماده معرفی شوند مگر اینکه کد واقعی آن‌ها اضافه و تست شود.

ورود فعلی، ورود مدیر به پنل اصلی است؛ صفحهٔ ورود به‌تنهایی به معنی وجود سامانهٔ ثبت‌نام مشتری نیست.

## معماری و مسیرها

| بخش | مسیر / مقصد |
|---|---|
| پنل | مسیر پایهٔ پنل که در شروع ساخته و در دیتابیس ذخیره می‌شود |
| VLESS WebSocket | `/pomp-ws` |
| VLESS XHTTP | `/pomp-xhttp` |
| اشتراک | مسیرهای ذخیره‌شده در تنظیمات دیتابیس، پیش‌فرض `/sub/` |
| سلامت سرویس | `/healthz` از طریق Caddy به پنل واقعی |

پورت عمومی از متغیر `PORT` پلتفرم خوانده می‌شود. Caddy درخواست‌های پنل، اشتراک و transportها را به سرویس‌های داخلی هدایت می‌کند.

## استقرار روی Railway

### پیش‌نیازهای واقعی

1. حساب Railway باید فعال و مجاز به ساخت پروژه باشد.
2. یک پروژه، Environment و Service واقعی در Railway بسازید.
3. مخزن GitHub و شاخهٔ `main` را به سرویس متصل کنید و Builder را روی Dockerfile قرار دهید.
4. یک Persistent Volume به مسیر **`/etc/x-ui`** متصل کنید؛ بدون آن ماندگاری دیتابیس عملیاتی تضمین نمی‌شود.
5. برای نصب تازه، نام کاربری پیش‌فرض مدیر `POMP_NET_ADMIN` است؛ در صورت نیاز می‌توانید آن را با `XUI_USERNAME` تغییر دهید. اگر `XUI_PASSWORD` را تنظیم نکنید، در اولین راه‌اندازی دیتابیس تازه یک رمز تصادفی قوی ساخته و فقط یک‌بار در لاگ اولیهٔ سرویس نمایش داده می‌شود. در صورت تنظیم رمز دستی، حداقل ۱۶ کاراکتر باشد. رمز را در GitHub یا کد منبع قرار ندهید.
6. دامنهٔ عمومی Railway را بسازید و پس از آن دامنهٔ اختصاصی و DNS را تنظیم کنید.
7. پس از Deploy، سلامت، ورود مدیر، ساخت کاربر، لینک اشتراک، restart و اتصال بیرونی V2RayNG را جداگانه آزمایش کنید.

### GitHub Actions Secrets

Workflow استقرار به این چهار Secret نیاز دارد:

- `RAILWAY_TOKEN`
- `RAILWAY_PROJECT_ID`
- `RAILWAY_ENVIRONMENT_ID`
- `RAILWAY_SERVICE_ID`

مقادیر محرمانه را در چت، README یا commit قرار ندهید. توکنی که قبلاً افشا شده باید لغو و با توکن تازه جایگزین شود.

**وضعیت استقرار:** وجود فایل Workflow به معنی وجود پروژه یا Deploy زنده نیست. تا زمانی که Railway پروژه و سرویس را ایجاد نکرده، Volume متصل نشده و اجرای Deploy موفق نشده باشد، هیچ URL عملیاتی یا اتصال V2RayNG تأییدشده‌ای وجود ندارد.

## حفظ اطلاعات دیتابیس

- دیتابیس عملیاتی را برای سبز کردن تست‌ها پاک یا بازسازی نکنید.
- پیش از Migration، نسخهٔ پشتیبان SQLite ساخته و integrity آن بررسی می‌شود.
- آزمایش ارتقا باید روی کپی دیتابیس انجام شود.
- در صورت شکست backup یا migration، شروع سرویس متوقف می‌شود.
- حفظ اطلاعات روی سرور عملیاتی فقط پس از آزمون با نسخهٔ پشتیبان همان دیتابیس و بررسی نتیجه قابل تأیید است.

## بررسی وضعیت و اجرای تست‌ها

- [شاخهٔ main](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-/tree/main)
- [GitHub Actions](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-/actions)
- [تنظیم GitHub Actions Secrets](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-/settings/secrets/actions)
- [مستند استقرار فارسی](./RAILWAY-DEPLOY-FA.md)
- [مستند مرز قابلیت‌ها و وضعیت پروژه](./POMP-NET-CONTROL-PLANE-INTEGRATION.md)
- [مستند ایمنی Migration و معیارهای انتشار](./POMP-NET-SAFE-PARITY-REPAIR.md)

## مجوز و انتساب

این توزیع بر پایهٔ پروژه‌های متن‌باز منتشرشده تحت GPL-3.0 است. فایل‌های `LICENSE` و `NOTICE` باید همراه کد حفظ شوند. انتساب قانونی اجزای بالادستی به معنی نمایش برند آن‌ها در رابط مشتری نیست. جزئیات حقوقی و اعلان‌های حق نشر در همان فایل‌ها قرار دارند.

---

<div align="center">

**POMP NET MOHAMMAD**

کدنویسی و توسعه توسط تیم POMP NET MOHAMMAD

</div>
