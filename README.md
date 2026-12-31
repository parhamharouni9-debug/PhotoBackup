# PhotoBackup — بکاپ خودکار عکس‌های گالری روی سرور شخصی

اپ iOS با SwiftUI (iOS 16+، آیفون ۱۳) که همه‌ی عکس‌های گالری را یکی‌یکی به سرور شخصی شما آپلود می‌کند. فقط به **Photos** دسترسی می‌گیرد.

---

## ۱. نصب و اجرای سرور روی ویندوز

Python 3.10+ لازم است (برای `str | None` و `JSONResponse`).

```powershell
cd PhotoBackup
python -m venv .venv
.venv\Scripts\activate
pip install fastapi uvicorn
# یا: pip install fastapi[standard]

uvicorn server:app --host 0.0.0.0 --port 8000
```

پوشه‌ی `uploads/` خودکار ساخته می‌شود. برای دسترسی از بیرون، پورت ۸۰۰۰ را در Windows Firewall باز کنید یا از Cloudflare Tunnel استفاده کنید.

### جایگزینی کلید

در `server.py`:

```python
API_KEY = "YOUR-API-KEY"   # ← کلید واقعی خود را بگذارید
```

---

## ۲. تست سرور با curl

```bash
# آپلود یک عکس JPEG نمونه (اگر تستی در گوشی دارید)
curl -X POST "http://127.0.0.1:8000/upload" ^
  -H "X-API-Key: YOUR-API-KEY" ^
  -H "X-Asset-Id: test-001" ^
  -H "Content-Type: image/jpeg" ^
  --data-binary "@C:\path\to\photo.jpg"

# تست کلید اشتباه → باید ۴۰۱ برگردد
curl -i -X POST "http://127.0.0.1:8000/upload" ^
  -H "X-API-Key: wrong-key" -H "X-Asset-Id: test-002" ^
  -H "Content-Type: image/jpeg" --data-binary "abc"

# تست HEIC → باید با پسوند .heic ذخیره شود
curl -X POST "http://127.0.0.1:8000/upload" ^
  -H "X-API-Key: YOUR-API-KEY" ^
  -H "X-Asset-Id: test-heic" ^
  -H "Content-Type: image/heic" ^
  --data-binary "@C:\path\to\photo.heic"
```

پاسخ موفق: `{"ok": true, "size": 12345, "file": "test-001.jpg"}`

پاسخ خطای غیرمنتظره: HTTP 200 با `{"ok": false, "err": "..."}` (اپ این را ناموفق حساب می‌کند و در UserDefaults ذخیره نمی‌کند).

---

## ۳. Cloudflare Tunnel برای دامنه‌ی .ir

```bash
# نصب cloudflared (ویندوز)
winget install --id Cloudflare.cloudflared

# لاگین
cloudflared tunnel login

# ساخت تونل (نام دلخواه)
cloudflared tunnel create photobackup
# خروجی: Tunnel ID مثل 6f1c...-xxxx

# مسیردهی دامنه‌ی .ir به تونل
cloudflared tunnel route dns photobackup upload.example.ir

# در فایل config.yml (پوشه‌ی %USERPROFILE%\.cloudflared\):
# tunnel: <tunnel-id>
# credentials-file: C:\Users\<you>\.cloudflared\<tunnel-id>.json
# ingress:
#   - hostname: upload.example.ir
#     service: http://127.0.0.1:8000
#   - service: http_status:404

# اجرا
cloudflared tunnel run photobackup
```

### DNS دستی (اگر route کار نکرد)

در پنل DNS دامنه‌ی `.ir` یک رکورد CNAME بسازید:

| Type  | Name    | Target                           | Proxy |
|-------|---------|----------------------------------|-------|
| CNAME | upload  | `<tunnel-id>.cfargotunnel.com`   | Proxied (نارنجی) |

نکته: رکوردهای `.ir` را باید از پنل ثبت‌کننده/NIC یا پنل Cloudflare مدیریت کنید؛ ابتدا دامنه را به Cloudflare منتقل (nameserver) کنید.

---

## ۴. جایگزینی endpoint و apiKey در اپ

در `PhotoUploader.swift`:

```swift
private let endpoint = "https://YOUR-DOMAIN/upload"   // ← https://upload.example.ir/upload
private let apiKey = "YOUR-API-KEY"                   // ← همان API_KEY سرور
```

- `endpoint` باید با `https://` و مسیر `/upload` باشد.
- `apiKey` باید دقیقاً برابر `API_KEY` در `server.py` باشد (هدر `X-API-Key`).
- هدر `Content-Type` بر اساس نوع داده ست می‌شود: `application/jpeg` برای JPEG تبدیل‌شده (سرور `.jpg` ذخیره می‌کند) و در صورت شکست تبدیل، `image/heic`/`image/png`/`application/octet-stream`.

---

## ۵. چک‌لیست تست نهایی روی گوشی

1. اپ را در Xcode با Target iOS 16+ (iPhone 13) بسازید و ۴ فایل iOS (`PhotoBackupApp.swift`, `ContentView.swift`, `PhotoUploader.swift`, `Info.plist`) را به target اضافه کنید.
2. سرور را اجرا و تونل را وصل کنید؛ `https://upload.example.ir/upload` را با curl تست کنید.
3. اپ را نصب و باز کنید → دکمه‌ی «شروع بکاپ» → اجازه‌ی **Full Access** به Photos بدهید.
4. تعداد عکس‌ها نمایش داده شود و پیشرفت `i/total` جلو برود؛ متن وضعیت `موفق: X، ناموفق: Y، در حال آپلود i/total` باشد.
5. پس از پایان: `تمام شد ✅ — موفق: X، ناموفق: Y`.
6. پوشه‌ی `uploads/` را بررسی کنید: فایل‌ها با پسوند `.jpg` (یا `.png`/`.heic` در fallback) و اندازه‌ی درست ذخیره شده باشند.
7. اپ را ببندید و دوباره «شروع بکاپ» بزنید → عکس‌های موفق دوباره آپلود نشوند و فقط ناموفق‌ها دوباره تلاش شوند.
8. تست قطع اینترنت: عکس‌های ناموفق در `UserDefaults` ذخیره نشوند و در اجرای بعدی دوباره تلاش شوند.

---

## ۶. اسم scheme: PhotoBackup

نام scheme در Xcode برابر `PhotoBackup` است (هم‌نام با پروژه/اپ). هنگام Build & Run باید این scheme انتخاب باشد؛ اگر ساخته نشد از Product → Scheme → Manage Schemes یک scheme با نام `PhotoBackup` بسازید و target اپ را به آن وصل کنید.

---

## ۷. ساخت پروژه با XcodeGen

پروژه با [XcodeGen](https://github.com/yonaskolb/XcodeGen) از فایل `project.yml` ساخته می‌شود (نیازی به ساختن دستی target در Xcode نیست).

### نصب XcodeGen

```bash
# مک
brew install xcodegen

# ویندوز
choco install xcodegen
```

### ساخت پروژه

در پوشه‌ی `PhotoBackup/` (همان‌جا که `project.yml` است):

```bash
xcodegen generate
```

خروجی: `PhotoBackup.xcodeproj` ساخته می‌شود که شامل target اپ (`PhotoBackup`)، `Info.plist`، همه‌ی فایل‌های Swift پوشه‌ی `PhotoBackup/` و scheme مشترک `PhotoBackup` است.

نکات `project.yml`:
- `PRODUCT_BUNDLE_IDENTIFIER`: `com.example.photobackup`
- `GENERATE_INFOPLIST_FILE`: `NO` و `INFOPLIST_FILE`: `PhotoBackup/Info.plist`
- `SWIFT_VERSION`: `5.0`، `TARGETED_DEVICE_FAMILY`: `1` (iPhone)
- `deploymentTarget`: `16.0`
- بعد از هر تغییر در ساختار فایل‌ها دوباره `xcodegen generate` را اجرا کنید.

سپس `PhotoBackup.xcodeproj` را در Xcode باز کنید، scheme `PhotoBackup` را انتخاب کنید و روی آیفون ۱۳ (یا شبیه‌ساز iOS 16+) اجرا کنید.

---

## ساختار فایل‌ها

```
PhotoBackup/
├── PhotoBackupApp.swift     # نقطه‌ی ورود اپ (@main)
├── ContentView.swift        # صفحه‌ی اصلی، دکمه‌ی شروع، ProgressView
├── PhotoUploader.swift      # تبدیل HEIC→JPEG، آپلود، شمارنده‌ها، UserDefaults
├── Info.plist               # NSPhotoLibraryUsageDescription و ATS
├── project.yml              # تنظیمات XcodeGen برای ساخت PhotoBackup.xcodeproj
├── server.py                # FastAPI: POST /upload
└── README.md
```
