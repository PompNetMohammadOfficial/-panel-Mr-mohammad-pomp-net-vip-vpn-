# استقرار POMP NET MOHAMMAD روی Railway

این مخزن با Dockerfile ریشه ساخته می‌شود. سرویس وب داخل کانتینر روی `PORT` پلتفرم (پیش‌فرض 8080) گوش می‌دهد. Nginx درخواست‌های پنل، اشتراک، WebSocket و XHTTP را به هستهٔ 3x-ui و سرویس کمکی QR/سلامت هدایت می‌کند.

## وضعیت فعلی
- Workflow استقرار Railway در GitHub آماده است، اما برای اجرا باید پروژه، Environment و Service واقعی Railway وجود داشته باشند.
- شناسهٔ پروژه، Environment و Service در اتصال Railway شناخته شده‌اند، اما نقش اتصال فعلی `Viewer` است؛ خواندن تنظیمات Production و Volume با خطای مجوز رد می‌شود. انتخاب طرح/فعال‌سازی حساب باید توسط صاحب حساب انجام شود.
- در نتیجه mount واقعی Volume در `/etc/x-ui`، محتوای دیتابیس Production، دامنه و Deployment زنده از این اتصال تأیید نشده‌اند. تا رفع سطح دسترسی، هیچ تغییری روی سرویس یا Volume انجام نمی‌شود.

## راه‌اندازی درست
1. پس از فعال‌شدن حساب Railway، پروژه‌ای با نام `POMP-NET-MOHAMMAD` بسازید.
2. سرویس را از مخزن `PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-` و شاخهٔ `main` متصل کنید.
3. Builder را روی Dockerfile ریشه بگذارید.
4. پیش از هر اجرای Production، یک Railway Persistent Volume واقعی را به همان سرویس و دقیقاً به مسیر `/etc/x-ui` متصل کنید. سورس اصلی JinX-X4G نیز `XUI_DB_FOLDER=/etc/x-ui` را تعیین می‌کند؛ بنابراین مسیر دیتابیس SQLite، فایل وضعیت و پوشهٔ بکاپ باید همین مسیر بماند.
5. وجود Volume فقط با نوشتن این مسیر در مستندات یا Dockerfile ایجاد نمی‌شود؛ باید در Railway به سرویس وصل شود. Railway متغیرهای `RAILWAY_VOLUME_NAME` و `RAILWAY_VOLUME_MOUNT_PATH` را هنگام اتصال Volume تزریق می‌کند. شروع سرویس در محیط Production اکنون بدون این متغیرها و mount واقعی در `/etc/x-ui` با خطای امن متوقف می‌شود تا دیتابیس روی فایل‌سیستم موقت ساخته نشود.
6. اگر روی سرویس قبلاً دیتابیس وجود دارد، قبل از اتصال Volume جدید از آن نسخهٔ پشتیبان امن تهیه و داده‌ها را به Volume منتقل/بازیابی کنید. اتصال یک Volume خالی روی `/etc/x-ui` فایل‌های قبلی داخل کانتینر را می‌پوشاند؛ آن را به‌عنوان روش مهاجرت دیتابیس موجود استفاده نکنید.
7. در نصب تازه، `XUI_USERNAME` و `XUI_PASSWORD` امن را به‌عنوان Variables تنظیم کنید. رمز باید حداقل ۱۶ کاراکتر باشد. اگر رمز تنظیم نشود، رمز تصادفی ساخته می‌شود و فقط یک بار در لاگ اولین اجرا نمایش داده می‌شود.
8. دامنهٔ عمومی Railway را برای پورت کانتینر `8080` ایجاد کنید. سپس در صورت نیاز دامنهٔ اختصاصی خود را اضافه کنید.
9. Healthcheck از مسیر `/healthz` در `railway.json` استفاده می‌کند؛ این مسیر سلامت پنل و سرویس اشتراک را بررسی می‌کند.
10. پس از Deploy، وضعیت نهایی باید `SUCCESS` باشد؛ سپس ورود مدیر، ساخت کاربر آزمایشی، اشتراک و اتصال V2RayNG را جداگانه بررسی کنید.

## اثبات پایداری Volume در CI
- تست Docker ابتدا اجرای Production بدون Volume را عمداً اجرا می‌کند و انتظار دارد برنامه fail-closed شود.
- سپس همان image را با یک Docker named volume در `/etc/x-ui` اجرا می‌کند.
- پس از ساخت مدیر و Inboundهای آزمایشی، کانتینر کاملاً حذف و از نو ساخته می‌شود؛ همان Volume دوباره mount می‌شود.
- CI نام مدیر، تعداد Inboundها، شناسه‌ها، UUID، subId، پورت‌ها، مسیرهای WS/XHTTP و بکاپ‌های معتبر SQLite را پس از بازسازی کانتینر مقایسه می‌کند.
- این تست، رفتار واقعی persistence در Docker را اثبات می‌کند؛ وجود یا اتصال Volume در حساب Railway Production را اثبات نمی‌کند. آن مورد باید در تنظیمات Railway و پس از دسترسی مجاز جداگانه بررسی شود.

## حفظ دیتابیس موجود
- Volume عملیاتی قدیمی را به محیط آزمایشی متصل نکنید.
- ابتدا از دیتابیس واقعی نسخهٔ پشتیبان تهیه کنید و فقط روی یک کپی آزمایش کنید.
- در ارتقا، اسکریپت قبل از Migration از SQLite backup می‌گیرد و صحت آن را بررسی می‌کند.
- اطلاعات ورود مدیر موجود، شناسه‌ها، UUIDها، پورت‌ها، مسیرها و توکن‌های اشتراک نباید با برندسازی تغییر کنند.
- اگر تست حفظ داده‌ها موفق نشده است، نسخهٔ جدید را روی Volume اصلی Deploy نکنید.

## مسیرها و نام‌گذاری
- مسیر پنل به‌صورت تصادفی و پایدار ساخته می‌شود؛ مقدار پیش‌فرض اولیه `pompnet` است.
- مسیر VLESS WebSocket پیش‌فرض: `/pomp-ws`
- مسیر VLESS XHTTP پیش‌فرض: `/pomp-xhttp`
- مسیرهای اشتراک از تنظیمات دیتابیس خوانده می‌شوند و در نصب تازه از `/sub/`، `/sub-json/` و `/sub-clash/` استفاده می‌شود.
- نام Inboundهای مدیریت‌شده:
  - `💎 POMP NET MOHAMMAD | VIP · VLESS WS`
  - `⚡ POMP NET MOHAMMAD | PREMIUM · VLESS XHTTP`

## Secrets مربوط به GitHub Actions
Workflow دستی Railway به این GitHub Actions Secret نیاز دارد و علاوه بر آن باید ورودی `confirm_production=yes` را صریحاً انتخاب کنید. Merge یا Push به `main` Deploy را اجرا نمی‌کند:
- `RAILWAY_TOKEN` (شناسه‌های Project، Environment و Service در Workflow اختصاصی مالک مخزن ثابت هستند.)

توکن را در چت یا Commit قرار ندهید. مقادیر Secret فقط در تنظیمات GitHub Actions ثبت شوند. پیش از اجرای دستی Workflow، باید Volume فعلی را در Railway بررسی کنید، بکاپ دیتابیس را به‌صورت امن تهیه و صحت آن را تأیید کنید و مسیر Rollback را آماده داشته باشید.

## لینک‌ها
- [GitHub repository](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-)
- [GitHub Actions](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-/actions)
- [GitHub Actions Secrets](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-/settings/secrets/actions)
