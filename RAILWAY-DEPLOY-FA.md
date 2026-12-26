# استقرار POMP NET MOHAMMAD روی Railway

این مخزن با Dockerfile ریشه ساخته می‌شود. سرویس وب داخل کانتینر روی `PORT` پلتفرم (پیش‌فرض 8080) گوش می‌دهد. Nginx درخواست‌های پنل، اشتراک، WebSocket و XHTTP را به هستهٔ 3x-ui و سرویس کمکی QR/سلامت هدایت می‌کند.

## وضعیت فعلی
- Workflow استقرار Railway در GitHub آماده است، اما برای اجرا باید پروژه، Environment و Service واقعی Railway وجود داشته باشند.
- در بررسی فعلی حساب Railway هیچ پروژه‌ای دیده نشد و ساخت پروژه با پیام پایان‌یافتن دورهٔ آزمایشی متوقف شد. انتخاب طرح/فعال‌سازی حساب باید توسط صاحب حساب انجام شود.
- هیچ دامنه، Volume یا استقرار زنده‌ای هنوز تأیید نشده است.

## راه‌اندازی درست
1. پس از فعال‌شدن حساب Railway، پروژه‌ای با نام `POMP-NET-MOHAMMAD` بسازید.
2. سرویس را از مخزن `PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-` و شاخهٔ `main` متصل کنید.
3. Builder را روی Dockerfile ریشه بگذارید.
4. پیش از استفادهٔ عملیاتی، یک Persistent Volume به مسیر `/etc/x-ui` وصل کنید. این مسیر محل دیتابیس SQLite و فایل‌های پایدار پنل است.
5. در نصب تازه، `XUI_USERNAME` و `XUI_PASSWORD` امن را به‌عنوان Variables تنظیم کنید. رمز باید حداقل ۱۶ کاراکتر باشد. اگر رمز تنظیم نشود، رمز تصادفی ساخته می‌شود و فقط یک بار در لاگ اولین اجرا نمایش داده می‌شود.
6. دامنهٔ عمومی Railway را برای پورت کانتینر `8080` ایجاد کنید. سپس در صورت نیاز دامنهٔ اختصاصی خود را اضافه کنید.
7. Healthcheck از مسیر `/healthz` در `railway.json` استفاده می‌کند؛ این مسیر سلامت پنل و سرویس اشتراک را بررسی می‌کند.
8. پس از Deploy، وضعیت نهایی باید `SUCCESS` باشد؛ سپس ورود مدیر، ساخت کاربر آزمایشی، اشتراک و اتصال V2RayNG را جداگانه بررسی کنید.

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
Workflow خودکار Railway به این چهار GitHub Actions Secret نیاز دارد:
- `RAILWAY_TOKEN`
- `RAILWAY_PROJECT_ID`
- `RAILWAY_ENVIRONMENT_ID`
- `RAILWAY_SERVICE_ID`

توکن را در چت یا Commit قرار ندهید. توکن قبلی که در گفتگو افشا شده باید لغو و با توکن جدید جایگزین شود.

## لینک‌ها
- [GitHub repository](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-)
- [GitHub Actions](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-/actions)
- [GitHub Actions Secrets](https://github.com/PompNetMohammadOfficial/-panel-Mr-mohammad-pomp-net-vip-vpn-/settings/secrets/actions)
