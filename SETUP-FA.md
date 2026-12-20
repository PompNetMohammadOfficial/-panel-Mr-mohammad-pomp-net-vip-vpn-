# 3x-ui (v2.9.4) با بنر کانال POMP NET MOHAMMAD — دیپلوی روی Railway

## مراحل
۱. یک ریپازیتوری گیت‌هاب بسازید و همهٔ فایل‌های این پوشه را در ریشهٔ آن قرار دهید.
۲. در Railway: ‏New Project ← Deploy from GitHub repo ← همین ریپو. (Dockerfile خودکار شناسایی می‌شود.)
۳. در Settings ← Networking روی **Generate Domain** بزنید (پورت را خالی بگذارید؛ برنامه روی `$PORT` گوش می‌دهد).
۴. **Volume** بسازید و به مسیر `/etc/x-ui` متصل کنید تا دیتابیس با هر دیپلوی پاک نشود.
۵. (اختیاری ولی توصیه‌شده) متغیرهای `XUI_USERNAME` و `XUI_PASSWORD` را تنظیم کنید.
۶. منطقهٔ سرویس را روی **اروپا (EU West)** بگذارید؛ سرعت واقعی به منطقه و اینترنت کاربر بستگی دارد.

## ورود به پنل
آدرس پنل: `https://<دامنه>.up.railway.app/superjinx/` — نام کاربری: **admin** — رمز: **admin**

## چه چیزهایی خودکار ساخته می‌شود
- اینباند **@pompnet**: ‏VLESS + WebSocket، مسیر `/pomp-ws` (اصلی)
- اینباند **@pompnet XHTTP**: ‏VLESS + XHTTP، مسیر `/pomp-xhttp`، حالت auto
- یک کلاینت پیش‌فرض (`jinx` / `jinx-x`) با UUID تصادفی و subId مشترک
- سابسکریپشن: `https://<دامنه>/sub/<subId>`
- TLS را خود Railway انجام می‌دهد (داخل پنل TLS نداریم). sniffing ‏(http,tls,quic) و tcpFastOpen/tcpNoDelay فعال است، لاگ در سطح warning.

## لینک سابسکریپشن کجاست؟
- در لاگ دیپلوی Railway خطی مثل: `==> Panel: ... Sub: https://.../sub/xxxx`
- یا در پنل: Inbounds ← کلاینت jinx ← آیکون QR/اطلاعات.

## مسیرها روی یک پورت ($PORT)
`/pomp-ws` ← Xray WS ‏| `/pomp-xhttp` ← Xray XHTTP ‏| `/<sub-path>/` ، `/<sub-path>-json/` ، `/<sub-path>-clash/` ← سرور سابسکریپشن ‏| `/<panel-path>/` ← پنل ‏| بقیه ← 404

## نکته
اینباند جدید بسازید فقط اگر از طریق WS/XHTTP و مسیر Caddyfile قابل دسترسی باشد؛ Railway فقط یک پورت HTTP عمومی می‌دهد.
کانال ما: https://t.me/pompnet
